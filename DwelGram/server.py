import hashlib
import os
import secrets
import sqlite3
import time
from collections import defaultdict, deque
from contextlib import closing
from threading import Lock

from fastapi import FastAPI, Header, HTTPException, Request
from pydantic import BaseModel, Field
import bot

app = FastAPI(docs_url=None, redoc_url=None)
lock = Lock()

rates = defaultdict(deque)


class Number(BaseModel):
    number: str = Field(pattern=r"^\+(7|380|888)(?:-DG-)?[0-9]{8}$")


class Login(Number):
    ticket: str = Field(min_length=30,max_length=64)


class Letter(Number):
    body: str = Field(min_length=1, max_length=4000)


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


@app.post("/approve")
def issue(data: Number, request: Request):
    now = time.monotonic()
    with lock, closing(bot.connect()) as db:
        for key in list(rates):
            if rates[key][-1] <= now - 600:
                del rates[key]
        for key, limit in [(("ip",request.client.host),30), ("all",300), (data.number,4)]:
            times = rates[key]
            while times and times[0] <= now - 600:
                times.popleft()
            if len(times) >= limit or (key == data.number and times and times[-1] > now - 60):
                raise HTTPException(429)
            times.append(now)
        row = db.execute("SELECT owner FROM accounts WHERE id=?", (data.number,)).fetchone()
        ticket = secrets.token_urlsafe(24)
        with db:
            db.execute("DELETE FROM approvals WHERE expires<=? OR account=?", (time.time(), data.number))
            if row:
                db.execute("INSERT INTO approvals(ticket,account,expires) VALUES(?,?,?)",
                           (digest(ticket),data.number,time.time()+300))
    if row:
        try:
            bot.telegram("sendMessage", chat_id=row[0], protect_content=True,
                         text=f"Вход в DwelGram для {data.number}. Подтверди только свой запрос на доверенном сервере в течение 5 минут.",
                         reply_markup={"inline_keyboard":[[{"text":"Подтвердить вход","callback_data":"allow:"+digest(ticket)[:48]}]]})
        except Exception:
            raise HTTPException(503) from None
    return {"ticket":ticket}


@app.post("/login")
def login(data: Login):
    token = secrets.token_urlsafe(32)
    with closing(bot.connect()) as db, db:
        used = db.execute("""DELETE FROM approvals WHERE ticket=? AND account=?
                            AND approved=1 AND expires>?""",
                          (digest(data.ticket),data.number,time.time())).rowcount
        if not used:
            raise HTTPException(401)
        db.execute("INSERT OR IGNORE INTO collectibles(account,animation) VALUES(?,?)",
                   (data.number,secrets.choice(["GiftUpgraded","GiftUnpack","PremiumStar"])))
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


def is_admin(db, number):
    owner = os.getenv("DWEL_ADMIN_ID", "")
    prefix = os.getenv("DWEL_ADMIN_PREFIX", "+7")
    if prefix not in bot.PREFIXES or not owner.isascii() or not owner.isdecimal():
        return False
    row = db.execute("SELECT owner FROM accounts WHERE id=? AND prefix=?", (number, prefix)).fetchone()
    return bool(row and row[0] > 0 and str(row[0]) == owner)


@app.get("/profile")
def profile(authorization: str = Header(""), number: str | None = None):
    with closing(bot.connect()) as db:
        user = identity(db, authorization)
        target = user if number is None else number
        if not db.execute("SELECT 1 FROM accounts WHERE id=?", (target,)).fetchone():
            raise HTTPException(404)
        admin = is_admin(db, target)
        gift = db.execute("SELECT serial,animation FROM collectibles WHERE account=?", (target,)).fetchone()
        return {"serial":gift[0] if gift else None,"animation":gift[1] if gift else None,"number": target, "title": "Разработчик" if admin else None,
                "canAdmin": admin and target == user}


@app.get("/admin/stats")
def stats(authorization: str = Header("")):
    with closing(bot.connect()) as db:
        if not is_admin(db, identity(db, authorization)):
            raise HTTPException(403)
        return {"accounts": db.execute("SELECT COUNT(*) FROM accounts").fetchone()[0],
                "messages": db.execute("SELECT COUNT(*) FROM messages").fetchone()[0]}
