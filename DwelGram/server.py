import sqlite3
import hashlib
import secrets
import time
from collections import defaultdict, deque
from contextlib import closing
from threading import Lock

from fastapi import FastAPI, Header, HTTPException, Request
from pydantic import BaseModel, Field
import bot

app = FastAPI(docs_url=None, redoc_url=None)
lock = Lock()
pending = {}
rates = defaultdict(deque)


class Number(BaseModel):
    number: str = Field(pattern=r"^\+(7|380|888)-DG-[0-9]{8}$")


class Login(Number):
    code: str = Field(pattern=r"^[0-9]{6}$")


class Letter(Number):
    body: str = Field(min_length=1, max_length=4000)


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


@app.post("/code")
def issue(data: Number, request: Request):
    now = time.monotonic()
    with lock, closing(bot.connect()) as db:
        for key in list(rates):
            if rates[key][-1] <= now - 600:
                del rates[key]
        for key in list(pending):
            if pending[key][1] <= now:
                del pending[key]
        for key, limit in [(("ip",request.client.host),30), ("all",300), (data.number,4)]:
            times = rates[key]
            while times and times[0] <= now - 600:
                times.popleft()
            if len(times) >= limit or (key == data.number and times and times[-1] > now - 60):
                raise HTTPException(429)
            times.append(now)
        row = db.execute("SELECT owner FROM accounts WHERE id=?", (data.number,)).fetchone()
        if not row:
            return {"ok":True}
        code = f"{secrets.randbelow(1000000):06}"
        pending[data.number] = [code, now+300, 5]
    try:
        bot.telegram("sendMessage", chat_id=row[0], protect_content=True,
                     text=f"Код входа в DwelGram для {data.number} — {code}. Действует 5 минут. Никому его не сообщай.")
    except Exception:
        with lock:
            if pending.get(data.number, [None])[0] == code:
                del pending[data.number]
        raise HTTPException(503) from None
    return {"ok":True}


@app.post("/login")
def login(data: Login):
    with lock:
        item = pending.get(data.number)
        if not item or item[1] <= time.monotonic() or item[2] <= 0:
            raise HTTPException(401)
        item[2] -= 1
        if not secrets.compare_digest(item[0], data.code):
            raise HTTPException(401)
        del pending[data.number]
    token = secrets.token_urlsafe(32)
    with closing(bot.connect()) as db, db:
        db.execute("DELETE FROM sessions WHERE expires<=?", (time.time(),))
        db.execute("INSERT INTO sessions VALUES(?,?,?)", (digest(token),data.number,int(time.time())+86400))
    return {"token":token}


def identity(db, auth):
    if auth.startswith("Bearer "):
        row = db.execute("SELECT account FROM sessions WHERE token=? AND expires>?",
                         (digest(auth[7:]),time.time())).fetchone()
        if row:
            return row[0]
    raise HTTPException(401)


@app.post("/messages")
def send(data: Letter, authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        sender = identity(db,authorization)
        if not data.body.strip():
            raise HTTPException(422)
        if not db.execute("SELECT 1 FROM accounts WHERE id=?", (data.number,)).fetchone():
            raise HTTPException(404)
        db.execute("INSERT INTO messages(sender,recipient,body,sent) VALUES(?,?,?,?)",
                   (sender,data.number,data.body,int(time.time())))
    return {"ok":True}


@app.get("/messages")
def inbox(authorization: str = Header("")):
    with closing(bot.connect()) as db:
        user = identity(db,authorization)
        db.row_factory = sqlite3.Row
        rows = db.execute("SELECT * FROM messages WHERE sender=? OR recipient=? ORDER BY id DESC LIMIT 100",
                          (user,user)).fetchall()
        return [dict(row) for row in reversed(rows)]
