import base64
import hashlib
import os
import secrets
import sqlite3
import time
from collections import defaultdict, deque
from contextlib import closing
from threading import Lock, BoundedSemaphore
from typing import Literal

from fastapi import FastAPI, Header, HTTPException, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
import bot

app = FastAPI(docs_url=None, redoc_url=None)
@app.exception_handler(RequestValidationError)
async def validation_error(request, exc):
    return JSONResponse(status_code=422,content={"detail":"Invalid input"})

lock = Lock()

rates = defaultdict(deque)


class Number(BaseModel):
    number: str = Field(pattern=r"^\+(7|380|888)(?:-DG-)?[0-9]{8}$")


class Login(Number):
    ticket: str = Field(min_length=30,max_length=64)


class Letter(BaseModel):
    voice: str | None = Field(default=None,max_length=2000000)
    replyTo: int | None = Field(default=None,gt=0)
    number: str = Field(min_length=2,max_length=40)
    body: str = Field(default="", max_length=4000)
    photo: str | None = Field(default=None,max_length=2800000)


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


@app.post("/approve")
def issue(data: Number, request: Request):
    if os.getenv("DWEL_NATIVE_ONLY") == "1":
        raise HTTPException(404)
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
    if os.getenv("DWEL_NATIVE_ONLY") == "1": raise HTTPException(404)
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
            return row["account"] if isinstance(row,dict) else row[0]
    raise HTTPException(401)


@app.post("/messages")
def send(data: Letter, authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        sender = identity(db,authorization)
        photo = None
        if data.photo:
            try:
                photo = base64.b64decode(data.photo,validate=True)
            except ValueError:
                raise HTTPException(422)
            if not photo.startswith(b"\xff\xd8\xff") or not photo.endswith(b"\xff\xd9"):
                raise HTTPException(422)
        audio = None
        if data.voice:
            try:
                audio = base64.b64decode(data.voice,validate=True)
            except ValueError:
                raise HTTPException(422)
            if photo or len(audio)<32 or audio[4:8]!=b"ftyp" or b"mdat" not in audio:
                raise HTTPException(422)
        if not data.body.strip() and not photo and not audio:
            raise HTTPException(422)
        address = data.number
        space = db.execute("SELECT reply,creator FROM spaces WHERE address=?", (address,)).fetchone()
        if space:
            if address.startswith("!") and sender != space[1]:
                raise HTTPException(403)
            if address.startswith("#") and not db.execute(
                    "SELECT 1 FROM members WHERE address=? AND account=?", (address,sender)).fetchone():
                raise HTTPException(403)
        elif not db.execute("SELECT 1 FROM accounts WHERE id=?", (address,)).fetchone():
            raise HTTPException(404)
        insert = "INSERT INTO messages(sender,recipient,body,sent) VALUES(?,?,?,?)"
        message_id = db.execute(insert+" RETURNING id",(sender,address,data.body,int(time.time()))).fetchone()[0]
        if audio:
            db.execute("INSERT INTO voices VALUES(?,?)",(message_id,audio))
        if data.replyTo:
            if not db.execute(f"SELECT 1 FROM messages WHERE id=:original AND id<:current AND {VISIBLE} AND {DIALOG}=:peer",
                              dict(original=data.replyTo,current=message_id,user=sender,peer=address)).fetchone():
                raise HTTPException(422)
            db.execute("INSERT INTO quotes VALUES(?,?)",(message_id,data.replyTo))
        if not space and address!=sender:
            answer = db.execute("SELECT reply FROM spaces JOIN details ON automation=address AND creator=account WHERE account=?",(address,)).fetchone()
            if answer and answer[0]:
                db.execute(insert,(address,sender,"🤖 "+answer[0],int(time.time())))
        if photo:
            db.execute("INSERT INTO photos VALUES(?,?)",(message_id,photo))
        if space and space[0]:
            db.execute(insert,(address,sender,space[0],int(time.time())))
    return {"ok":True}


VISIBLE = """(sender=:user OR recipient=:user OR
    (substr(recipient,1,1) IN ('#','!') AND recipient IN
      (SELECT address FROM members WHERE account=:user)))"""
DIALOG = """CASE WHEN sender=:user OR substr(recipient,1,1) IN ('#','!')
                 THEN recipient ELSE sender END"""


@app.get("/messages")
def inbox(authorization: str = Header(""), number: str | None = None, before: int | None = None):
    with closing(bot.connect()) as db:
        db.row_factory = sqlite3.Row
        params = dict(user=identity(db,authorization),number=number,before=before)
        rows = db.execute(f"""SELECT *,CAST(EXISTS(SELECT 1 FROM voices WHERE message=messages.id) AS INTEGER) AS voice,CAST(EXISTS(SELECT 1 FROM photos WHERE message=messages.id) AS INTEGER) AS photo,
            (SELECT original FROM quotes WHERE message=messages.id) AS quoted,
            (SELECT m.body FROM quotes q JOIN messages m ON m.id=q.original WHERE q.message=messages.id) AS excerpt,
            (SELECT m.sender FROM quotes q JOIN messages m ON m.id=q.original WHERE q.message=messages.id) AS author
            FROM messages WHERE {VISIBLE}
            AND (CAST(:number AS TEXT) IS NULL OR {DIALOG}=:number) AND (CAST(:before AS BIGINT) IS NULL OR id<:before)
            ORDER BY id DESC LIMIT 100""",params).fetchall()
        return [dict(row) for row in reversed(rows)]


@app.get("/dialogs")
def dialogs(authorization: str = Header("")):
    with closing(bot.connect()) as db,db:
        person=identity(db,authorization)
        if db.execute("SELECT 1 FROM visibility WHERE account=? AND online='all'",(person,)).fetchone():
            db.execute("INSERT INTO activity VALUES(?,?) ON CONFLICT(account) DO UPDATE SET seen=excluded.seen",(person,int(time.time())))
        db.row_factory = sqlite3.Row
        rows = db.execute(f"""SELECT *,CAST(EXISTS(SELECT 1 FROM voices WHERE message=messages.id) AS INTEGER) AS voice,CAST(EXISTS(SELECT 1 FROM photos WHERE message=messages.id) AS INTEGER) AS photo FROM messages WHERE id IN
            (SELECT max(id) FROM messages WHERE {VISIBLE} GROUP BY {DIALOG})
            ORDER BY id DESC""",dict(user=identity(db,authorization)))
        verified = {r["address"] for r in db.execute("SELECT address FROM badges")}
        aliases = {r["target"]:r["handle"] for r in db.execute("SELECT target,handle FROM usernames WHERE assigned=1")}
        return [dict(row,verified=row["recipient"] in verified,alias=aliases.get(row["recipient"])) for row in rows]


class Change(BaseModel):
    id: int = Field(gt=0)
    body: str | None = Field(default=None,max_length=4000)


@app.post("/change")
def change(data: Change, authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        user = identity(db,authorization)
        if data.body is None:
            action = db.execute("DELETE FROM messages WHERE id=? AND sender=?", (data.id,user))
        elif data.body.strip():
            action = db.execute("UPDATE messages SET body=? WHERE id=? AND sender=?",
                                (data.body,data.id,user))
        else:
            raise HTTPException(422)
        if not action.rowcount:
            raise HTTPException(404)
        db.execute("DELETE FROM accepted_calls WHERE message=?",(data.id,))
    return {"ok":True}


@app.post("/logout")
def logout(authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        identity(db,authorization)
        db.execute("DELETE FROM sessions WHERE token=?",(digest(authorization[7:]),))
    return {"ok":True}


def is_admin(db, number):
    native = os.getenv("DWEL_ADMIN_NUMBER","")
    if native:
        return number == native and bool(db.execute(
            "SELECT 1 FROM credentials WHERE account=?", (number,)).fetchone())
    owner = os.getenv("DWEL_ADMIN_ID", "")
    prefix = os.getenv("DWEL_ADMIN_PREFIX", "+7")
    if prefix not in bot.PREFIXES or not owner.isascii() or not owner.isdecimal():
        return False
    row = db.execute("SELECT owner FROM accounts WHERE id=? AND prefix=?", (number, prefix)).fetchone()
    return bool(row and row[0] and row[0] > 0 and str(row[0]) == owner)


@app.get("/profile")
def profile(authorization: str = Header(""), number: str | None = None):
    with closing(bot.connect()) as db:
        user = identity(db, authorization)
        target = user if number is None else number
        if not db.execute("SELECT 1 FROM accounts WHERE id=?", (target,)).fetchone():
            raise HTTPException(404)
        admin = is_admin(db, target)
        gift = db.execute("SELECT serial,animation FROM collectibles WHERE account=?", (target,)).fetchone()
        result = {"serial":gift[0] if gift else None,"animation":gift[1] if gift else None,"number": target, "title": "Разработчик" if admin else None,
                "canAdmin": admin and target == user}
        info = db.execute("SELECT name,avatar FROM identities WHERE account=?", (target,)).fetchone()
        if info:
            result.update(name=info[0],avatar=info[1])
        details = db.execute("SELECT surname,bio,handle,birthday,accent,channel,automation FROM details WHERE account=?",(target,)).fetchone()
        if details:
            result.update(dict(zip(["surname","bio","handle","birthday","accent","channel","automation"],details)))
            if target != user:
                result.pop("automation")
        visibility=db.execute("SELECT birthday,bio,online FROM visibility WHERE account=?",(target,)).fetchone() or ("nobody","all","nobody")
        if user==target:
            if details: result.update(birthdayVisibility=visibility[0],bioVisibility=visibility[1],onlineVisibility=visibility[2])
        else:
            if visibility[0]!="all":
                result.pop("birthday",None)
            if visibility[1]!="all":
                result.pop("bio",None)
            if visibility[2]=="all":
                stamp=db.execute("SELECT seen FROM activity WHERE account=?",(target,)).fetchone()
                if stamp:
                    result["lastSeen"]=stamp[0]
        status=db.execute("SELECT emoji FROM emoji_status WHERE account=?",(target,)).fetchone()
        if status: result["emoji"]=status[0]
        public_name=db.execute("SELECT handle FROM usernames WHERE target=?",(target,)).fetchone()
        if public_name:
            result["handle"]=public_name[0]
        result["collection"] = [dict(serial=a,name=g,variant=v) for a,g,v in db.execute(
            "SELECT id,gift,variant FROM awards JOIN upgrades ON award=id WHERE account=? ORDER BY id DESC",(target,))]
        if not result["collection"]:
            result.pop("collection")
        result["gifts"] = [dict(name=g,count=c) for g,c in db.execute(
            "SELECT gift,count(*) FROM awards WHERE account=? AND gift IS NOT NULL AND NOT EXISTS(SELECT 1 FROM upgrades WHERE award=awards.id) GROUP BY gift",(target,))]
        if target == user:
            result["stars"] = db.execute("SELECT coalesce(sum(stars),0) FROM awards WHERE account=?", (user,)).fetchone()[0]
        return result


@app.get("/admin/stats")
def stats(authorization: str = Header("")):
    with closing(bot.connect()) as db:
        if not is_admin(db, identity(db, authorization)):
            raise HTTPException(403)
        return {"accounts": db.execute("SELECT COUNT(*) FROM accounts").fetchone()[0],
                "messages": db.execute("SELECT COUNT(*) FROM messages").fetchone()[0]}


class Award(Number):
    stars: int = Field(default=0,ge=0,le=1000000)
    gift: str | None = None


@app.post("/admin/award")
def award(data: Award, authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        actor = identity(db,authorization)
        if not is_admin(db,actor):
            raise HTTPException(403)
        if data.gift not in (None,"Сердце","Роза","Мишка","Букет","Кольцо","Бриллиант","Кубок","Ракета","Торт","Подарок","Шампанское","Звезда") or not (data.stars or data.gift):
            raise HTTPException(422)
        if not db.execute("SELECT 1 FROM accounts WHERE id=?", (data.number,)).fetchone():
            raise HTTPException(404)
        db.execute("INSERT INTO awards(actor,account,stars,gift,created) VALUES(?,?,?,?,?)",
                   (actor,data.number,data.stars,data.gift,int(time.time())))
    return {"ok":True}


class Space(BaseModel):
    channel: bool = False
    name: str = Field(pattern=r"^[a-zA-Zа-яА-ЯёЁ0-9_]{2,32}$")
    members: str = Field(default="",max_length=2000)
    reply: str = Field(default="",max_length=1000)


@app.post("/spaces")
def create_space(data: Space, authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        actor = identity(db,authorization)
        if not is_admin(db,actor):
            raise HTTPException(403)
        reply = data.reply.strip()
        if reply and data.channel:
            raise HTTPException(422)
        address = ("@" if reply else "!" if data.channel else "#") + data.name
        if reply:
            reserve_handle(db,address,data.name.lower(),False)
        members = {n.strip() for n in data.members.split(",") if n.strip()} | {actor}
        if len(members)>100 or (reply and data.members):
            raise HTTPException(422)
        if not db.execute("INSERT OR IGNORE INTO spaces VALUES(?,?,?)",(address,actor,reply)).rowcount:
            raise HTTPException(409)
        for n in members:
            if not db.execute("SELECT 1 FROM accounts WHERE id=?", (n,)).fetchone():
                raise HTTPException(404)
            db.execute("INSERT INTO members VALUES(?,?)",(address,n))
        if not reply:
            db.execute("INSERT INTO messages(sender,recipient,body,sent) VALUES(?,?,?,?)",
                       (actor,address,"Канал создан" if data.channel else "Чат создан",int(time.time())))
        return {"address":address}


@app.get("/voices/{message_id}")
def download_voice(message_id: int, authorization: str = Header("")):
    with closing(bot.connect()) as db:
        row = db.execute(f"""SELECT audio FROM voices JOIN messages ON messages.id=voices.message
            WHERE message=:id AND {VISIBLE}""",dict(id=message_id,user=identity(db,authorization))).fetchone()
        if not row:
            raise HTTPException(404)
        return Response(content=row[0],media_type="audio/mp4")


@app.get("/photos/{message_id}")
def download(message_id: int, authorization: str = Header("")):
    with closing(bot.connect()) as db:
        row = db.execute(f"""SELECT jpeg FROM photos JOIN messages ON messages.id=photos.message
            WHERE message=:id AND {VISIBLE}""",dict(id=message_id,user=identity(db,authorization))).fetchone()
        if not row:
            raise HTTPException(404)
        return Response(content=row[0],media_type="image/jpeg",headers={"Cache-Control":"private, no-store"})


# Native DwelGram accounts do not require Telegram.

derivations = BoundedSemaphore(2)


class Signup(BaseModel):
    proof: str = Field(min_length=32,max_length=128)
    number: str = Field(pattern=r"^\+(7|380|888)[0-9]{8}$")
    name: str = Field(default="",max_length=64)
    avatar: str = Field(default="",max_length=400000)
    prefix: Literal["+7","+380","+888"]
    password: str = Field(min_length=12,max_length=128)


class Signin(Number):
    password: str = Field(min_length=12,max_length=128)


def password_hash(password, salt):
    with derivations:
        return hashlib.scrypt(password.encode(), salt=salt, n=65536, r=8, p=2, maxmem=96*1024*1024)


def limit_auth(request, action, limit):
    with lock:
        now = time.monotonic()
        for key in list(rates):
            if rates[key][-1] <= now - 600:
                del rates[key]
        for key,cap in [(("native",request.client.host,action),limit),("native-total",200)]:
            times = rates[key]
            while times and times[0] <= now-600:
                times.popleft()
            if len(times) >= cap:
                raise HTTPException(429)
            times.append(now)


def native_session(db, account):
    token = secrets.token_urlsafe(32)
    db.execute("DELETE FROM sessions WHERE expires<=?",(time.time(),))
    db.execute("INSERT INTO sessions VALUES(?,?,?)",(digest(token),account,int(time.time())+86400))
    return {"number":account,"token":token}


@app.get("/health")
def health():
    return {"service":"DwelGram","temporary":os.getenv("DWEL_TEMPORARY")=="1"}


class BotChoice(BaseModel):
    prefix: Literal["+7","+380","+888"]


@app.post("/bot/number")
def issue_number(data: BotChoice, request: Request):
    limit_auth(request,"number",10)
    with closing(bot.connect()) as db, db:
        return bot.reserve(db,data.prefix)


@app.post("/lookup")
def lookup(data: Number, request: Request):
    limit_auth(request,"lookup",20)
    with closing(bot.connect()) as db:
        return {"exists": bool(db.execute("SELECT 1 FROM accounts WHERE id=?", (data.number,)).fetchone())}


@app.post("/register")
def register(data: Signup, request: Request):
    limit_auth(request,"register",5)
    if data.number and (not data.number.startswith(data.prefix) or not data.name.strip()):
        raise HTTPException(422)
    if data.avatar:
        try:
            image = base64.b64decode(data.avatar,validate=True)
        except ValueError:
            raise HTTPException(422)
        if not image.startswith(b"\xff\xd8\xff") or not image.endswith(b"\xff\xd9"):
            raise HTTPException(422)
    salt = secrets.token_bytes(16)
    verifier = password_hash(data.password,salt)
    with closing(bot.connect()) as db, db:
        number = data.number
        if not db.execute("DELETE FROM reservations WHERE number=? AND proof=? AND expires>?",
                          (number,digest(data.proof),int(time.time()))).rowcount:
            raise HTTPException(403)
        if not db.execute("INSERT OR IGNORE INTO accounts VALUES(?,NULL,?)",(number,data.prefix)).rowcount:
            raise HTTPException(409)
        db.execute("INSERT INTO credentials VALUES(?,?,?)",(number,salt,verifier))
        db.execute("INSERT INTO identities VALUES(?,?,?)",(number,data.name.strip(),data.avatar))
        return native_session(db,number)


@app.post("/signin")
def signin(data: Signin, request: Request):
    limit_auth(request,"signin",15)
    with closing(bot.connect()) as db, db:
        row = db.execute("SELECT salt,verifier FROM credentials WHERE account=?",(data.number,)).fetchone()
        actual = password_hash(data.password,row[0] if row else secrets.token_bytes(16))
        if not row or not secrets.compare_digest(actual,row[1]):
            raise HTTPException(401)
        return native_session(db,data.number)


@app.middleware("http")
async def request_limits(request, call_next):
    if request.method == "POST":
        size = request.headers.get("content-length","")
        if not size.isdecimal() or len(size)>9 or int(size)>3000000:
            return Response(status_code=413)
        if os.getenv("DWEL_TEMPORARY")=="1":
            path = os.getenv("DWEL_DB","dwel.db")
            if os.path.exists(path) and os.stat(path).st_size > 250000000 and request.url.path in ("/register","/messages"):
                return Response(status_code=507)
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store"
    return response


class EditProfile(BaseModel):
    name: str = Field(min_length=1,max_length=64)
    surname: str = Field(default="",max_length=64)
    bio: str = Field(default="",max_length=70)
    avatar: str = Field(default="",max_length=400000)
    handle: str = Field(default="",pattern=r"^(?:[a-zA-Z][a-zA-Z0-9_]{0,31})?$")
    birthday: str = Field(default="",pattern=r"^(?:(?:[0-9]{4}-|--)[0-9]{2}-[0-9]{2})?$")
    birthdayVisibility: Literal["all","nobody"]="nobody"
    bioVisibility: Literal["all","nobody"]="all"
    onlineVisibility: Literal["all","nobody"]="nobody"
    accent: Literal["blue","green","purple","orange"] = "blue"
    channel: str = Field(default="",max_length=33)
    automation: str = Field(default="",max_length=33)


@app.post("/profile/edit")
def edit_profile(data: EditProfile, authorization: str = Header("")):
    import datetime
    with closing(bot.connect()) as db, db:
        user = identity(db,authorization)
        if not data.name.strip():
            raise HTTPException(422)
        try:
            if data.birthday:
                if data.birthday.startswith("--"):
                    datetime.date.fromisoformat("2024"+data.birthday[1:])
                else:
                    day=datetime.date.fromisoformat(data.birthday)
                    if day.year<1900 or day>datetime.date.today():
                        raise ValueError()
            if data.avatar:
                raw = base64.b64decode(data.avatar,validate=True)
                if not raw.startswith(b"\xff\xd8\xff") or not raw.endswith(b"\xff\xd9"):
                    raise ValueError()
        except ValueError:
            raise HTTPException(422)
        for address, prefix in [(data.channel,"!"),(data.automation,"@")]:
            if address and (not address.startswith(prefix) or not db.execute("SELECT 1 FROM spaces WHERE address=? AND creator=?",(address,user)).fetchone()):
                raise HTTPException(403)
        if data.handle and db.execute("SELECT 1 FROM details WHERE handle=? AND account<>?",(data.handle.lower(),user)).fetchone():
            raise HTTPException(409)
        if 0 < len(data.handle) < 4 and not db.execute("SELECT 1 FROM usernames WHERE target=? AND handle=? AND assigned=1",(user,data.handle.lower())).fetchone():
            raise HTTPException(403)
        reserve_handle(db,user,data.handle.lower(),False)
        db.execute("DELETE FROM details WHERE account=?",(user,))
        if not db.execute("INSERT OR IGNORE INTO details VALUES(?,?,?,?,?,?,?,?)",(user,data.surname,data.bio,data.handle.lower() or None,data.birthday,data.accent,data.channel,data.automation)).rowcount:
            raise HTTPException(409)
        db.execute("DELETE FROM visibility WHERE account=?",(user,))
        db.execute("INSERT INTO visibility VALUES(?,?,?,?)",(user,data.birthdayVisibility,data.bioVisibility,data.onlineVisibility))
        if data.onlineVisibility!="all":
            db.execute("DELETE FROM activity WHERE account=?",(user,))
        db.execute("DELETE FROM identities WHERE account=?",(user,))
        db.execute("INSERT INTO identities VALUES(?,?,?)",(user,data.name.strip(),data.avatar))
    return {"ok":True}


class Upgrade(BaseModel):
    gift: str = Field(min_length=1,max_length=40)


@app.post("/gifts/upgrade")
def upgrade(data: Upgrade, authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        user = identity(db,authorization)
        item = db.execute("SELECT id FROM awards WHERE account=? AND gift=? AND NOT EXISTS(SELECT 1 FROM upgrades WHERE award=awards.id) ORDER BY id LIMIT 1",(user,data.gift)).fetchone()
        if not item or not db.execute("INSERT OR IGNORE INTO upgrades VALUES(?,?)",(item[0],secrets.choice(["Янтарь","Лазурь","Аметист","Изумруд"]))).rowcount:
            raise HTTPException(409)
        return {"serial":item[0]}


class Transfer(Number):
    gift: str = Field(default="",max_length=40)
    serial: int | None = Field(default=None,gt=0)


@app.post("/gifts/send")
def transfer(data: Transfer, authorization: str = Header("")):
    with closing(bot.connect()) as db, db:
        user = identity(db,authorization)
        if user==data.number or not db.execute("SELECT 1 FROM accounts WHERE id=?",(data.number,)).fetchone():
            raise HTTPException(422)
        if data.serial:
            row = db.execute("SELECT id,gift FROM awards JOIN upgrades ON award=id WHERE id=? AND account=?",(data.serial,user)).fetchone()
        else:
            row = db.execute("SELECT id,gift FROM awards WHERE account=? AND gift=? AND NOT EXISTS(SELECT 1 FROM upgrades WHERE award=id) ORDER BY id LIMIT 1",(user,data.gift)).fetchone()
        if not row:
            raise HTTPException(409)
        if data.serial: db.execute("DELETE FROM listings WHERE award=?",(data.serial,))
        # Star credits stay with the original recipient, even for combined awards.
        credit = db.execute("UPDATE awards SET stars=stars WHERE id=? AND account=? RETURNING stars",(row[0],user)).fetchone()
        if not credit:
            raise HTTPException(409)
        if credit[0]:
            db.execute("INSERT INTO awards(actor,account,stars,gift,created) VALUES(?,?,?,NULL,?)",(user,user,credit[0],int(time.time())))
        if not db.execute("UPDATE awards SET account=?,stars=0 WHERE id=? AND account=? AND EXISTS(SELECT 1 FROM upgrades WHERE award=awards.id)=? RETURNING id",(data.number,row[0],user,bool(data.serial))).fetchone():
            raise HTTPException(409)
        db.execute("INSERT INTO messages(sender,recipient,body,sent) VALUES(?,?,?,?)",(user,data.number,"🎁 "+row[1]+(" №"+str(row[0]) if data.serial else ""),int(time.time())))
    return {"ok":True}


def reserve_handle(db,target,handle,assigned):
    if handle in ("botfather","dwelgram","support","admin"):
        raise HTTPException(409)
    current=db.execute("SELECT handle,assigned FROM usernames WHERE target=?",(target,)).fetchone()
    if current and current[1] and not assigned:
        if current[0]!=handle:
            raise HTTPException(403)
        return
    if handle:
        other=db.execute("SELECT 1 FROM details WHERE handle=? AND account<>?",(handle,target)).fetchone()
        existing=db.execute("SELECT 1 FROM spaces WHERE lower(address)=? AND address<>?",("@"+handle,target)).fetchone()
        if other or existing:
            raise HTTPException(409)
    db.execute("DELETE FROM usernames WHERE target=?",(target,))
    if handle and not db.execute("INSERT OR IGNORE INTO usernames VALUES(?,?,?)",(handle,target,int(assigned))).rowcount:
        raise HTTPException(409)


class ChannelBadge(BaseModel):
    channel:str=Field(pattern=r"^![a-zA-Zа-яА-ЯёЁ0-9_]{2,32}$")
    enabled:bool


@app.post("/admin/verify")
def verify_channel(data:ChannelBadge,authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        admin=identity(db,authorization)
        if not is_admin(db,admin):
            raise HTTPException(403)
        if not db.execute("SELECT 1 FROM spaces WHERE address=?",(data.channel,)).fetchone():
            raise HTTPException(404)
        db.execute("DELETE FROM badges WHERE address=?",(data.channel,))
        if data.enabled:
            db.execute("INSERT INTO badges VALUES(?,?)",(data.channel,admin))
        return {"ok":True}


class Assignment(BaseModel):
    target:str=Field(min_length=2,max_length=40)
    handle:str=Field(pattern=r"^(?:[a-zA-Z][a-zA-Z0-9_]{0,31})?$")


@app.post("/admin/username")
def assign_name(data:Assignment,authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        if not is_admin(db,identity(db,authorization)):
            raise HTTPException(403)
        if not (db.execute("SELECT 1 FROM accounts WHERE id=?",(data.target,)).fetchone() or
                (data.target.startswith("!") and db.execute("SELECT 1 FROM spaces WHERE address=?",(data.target,)).fetchone())):
            raise HTTPException(404)
        handle=data.handle.lower()
        reserve_handle(db,data.target,handle,True)
        db.execute("UPDATE details SET handle=? WHERE account=?",(handle or None,data.target))
        return {"ok":True}


class Resolve(BaseModel):
    handle:str=Field(min_length=1,max_length=34)


@app.post("/resolve")
def resolve(data:Resolve,request:Request,authorization:str=Header("")):
    limit_auth(request,"resolve",40)
    with closing(bot.connect()) as db:
        user=identity(db,authorization)
        key=data.handle.lstrip("@").lower()
        row=db.execute("SELECT target FROM usernames WHERE handle=? UNION SELECT account FROM details WHERE handle=? UNION SELECT address FROM spaces WHERE lower(address)=?",(key,key,"@"+key)).fetchone()
        if not row or (row[0].startswith("!") and not db.execute("SELECT 1 FROM members WHERE address=? AND account=?",(row[0],user)).fetchone()):
            raise HTTPException(404)
        return {"address":row[0]}


class BotName(BaseModel):
    username:str=Field(pattern=r"^[a-zA-Z][a-zA-Z0-9_]{4,31}$")


class CreateBot(BotName):
    name:str=Field(min_length=1,max_length=48)


def issue_key(db,address,label):
    token="dg_"+secrets.token_urlsafe(32)
    db.execute("DELETE FROM botkeys WHERE address=?",(address,))
    db.execute("INSERT INTO botkeys VALUES(?,?,?)",(address,digest(token),label))
    return {"username":address,"token":token}


@app.post("/botfather/create")
def create_bot(data:CreateBot,request:Request,authorization:str=Header("")):
    limit_auth(request,"createbot",8)
    with closing(bot.connect()) as db,db:
        owner=identity(db,authorization)
        name=data.username.lower()
        if not name.endswith("bot") or not data.name.strip():
            raise HTTPException(422)
        address="@"+name
        if db.execute("SELECT 1 FROM spaces WHERE address=?",(address,)).fetchone():
            raise HTTPException(409)
        reserve_handle(db,address,name,False)
        if not db.execute("INSERT OR IGNORE INTO spaces VALUES(?,?,?)",(address,owner,"")).rowcount:
            raise HTTPException(409)
        return issue_key(db,address,data.name.strip())


@app.get("/botfather/list")
def my_bots(authorization:str=Header("")):
    with closing(bot.connect()) as db:
        user=identity(db,authorization)
        return [dict(username=a,name=b) for a,b in db.execute("SELECT spaces.address,label FROM spaces JOIN botkeys ON spaces.address=botkeys.address WHERE creator=? ORDER BY label",(user,))]


@app.post("/botfather/rotate")
def rotate(data:BotName,authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        user=identity(db,authorization)
        address="@"+data.username.lower()
        row=db.execute("SELECT label FROM botkeys JOIN spaces ON spaces.address=botkeys.address WHERE creator=? AND spaces.address=?",(user,address)).fetchone()
        if not row:
            raise HTTPException(403)
        return issue_key(db,address,row[0])


def api_bot(db,authorization):
    if authorization.startswith("Bearer dg_"):
        row=db.execute("SELECT address,label FROM botkeys WHERE fingerprint=?",(digest(authorization[7:]),)).fetchone()
        if row:
            return row
    raise HTTPException(401)


@app.get("/bot/v1/getMe")
def bot_me(authorization:str=Header("")):
    with closing(bot.connect()) as db:
        address,name=api_bot(db,authorization)
        return {"ok":True,"result":{"username":address[1:],"first_name":name,"is_bot":True}}


@app.get("/bot/v1/getUpdates")
def updates(offset:int=0,limit:int=50,authorization:str=Header("")):
    with closing(bot.connect()) as db:
        address,_=api_bot(db,authorization)
        if offset<0 or offset>9223372036854775807 or not 1<=limit<=100:
            raise HTTPException(422)
        items=db.execute("SELECT id,sender,body,sent FROM messages WHERE recipient=? AND id>=? ORDER BY id LIMIT ?",(address,offset,limit))
        return {"ok":True,"result":[{"update_id":i,"message":{"message_id":i,"date":sent,"chat":{"id":sender,"type":"private"},"text":body}} for i,sender,body,sent in items]}


class BotMessage(BaseModel):
    chat_id:str=Field(min_length=2,max_length=40)
    text:str=Field(min_length=1,max_length=4000)


@app.post("/bot/v1/sendMessage")
def bot_send(data:BotMessage,request:Request,authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        address,_=api_bot(db,authorization)
        limit_auth(request,"reply"+address,60)
        if not data.text.strip():
            raise HTTPException(422)
        if not db.execute("SELECT 1 FROM messages WHERE sender=? AND recipient=?",(data.chat_id,address)).fetchone():
            raise HTTPException(403)
        sent=int(time.time())
        mid=db.execute("INSERT INTO messages(sender,recipient,body,sent) VALUES(?,?,?,?) RETURNING id",(address,data.chat_id,data.text,sent)).fetchone()[0]
        return {"ok":True,"result":{"message_id":mid,"date":sent,"text":data.text,"chat":{"id":data.chat_id,"type":"private"}}}


@app.get("/calls")
def call_history(authorization:str=Header("")):
    with closing(bot.connect()) as db:
        user=identity(db,authorization)
        db.row_factory=sqlite3.Row
        return [dict(row) for row in db.execute("""SELECT id,sender,recipient,body,sent,joined FROM messages
            LEFT JOIN accepted_calls ON message=id WHERE (sender=? OR recipient=?)
            AND substr(sender,1,1)='+' AND substr(recipient,1,1)='+' AND body LIKE 'https://meet.jit.si/DwelGram-%'
            ORDER BY id DESC LIMIT 200""",(user,user))]


class Join(BaseModel):
    id:int=Field(gt=0)


@app.post("/calls/join")
def accept_invitation(data:Join,authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        user=identity(db,authorization)
        if not db.execute("SELECT 1 FROM messages WHERE id=? AND recipient=? AND body LIKE 'https://meet.jit.si/DwelGram-%'",(data.id,user)).fetchone():
            raise HTTPException(404)
        db.execute("INSERT OR IGNORE INTO accepted_calls VALUES(?,?)",(data.id,int(time.time())))
        return {"ok":True}

@app.get("/devices")
def devices(authorization:str=Header("")):
    with closing(bot.connect()) as db:
        user=identity(db,authorization)
        return [dict(current=t==digest(authorization[7:]),expires=e) for t,e in db.execute(
            "SELECT token,expires FROM sessions WHERE account=? AND expires>? ORDER BY expires DESC",(user,int(time.time())))]

@app.post("/devices/end")
def close_others(authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        user=identity(db,authorization)
        db.execute("DELETE FROM sessions WHERE account=? AND token<>?",(user,digest(authorization[7:])))
        return {"ok":True}

class StatusEmoji(BaseModel):
    emoji:str=Field(max_length=8)

@app.post("/profile/status")
def set_status(data:StatusEmoji,authorization:str=Header("")):
    if data.emoji and data.emoji not in "👋 ✨ 💤 🗺️ ✍️ 🔗 ⭐ 🎁 🔥 🎂 💎 🎉 🎲 ⚽️ 🏀 🎳 🎯 🚓 📍 🔍".split():
        raise HTTPException(422)
    with closing(bot.connect()) as db,db:
        user=identity(db,authorization)
        db.execute("DELETE FROM emoji_status WHERE account=?",(user,))
        if data.emoji: db.execute("INSERT INTO emoji_status VALUES(?,?)",(user,data.emoji))
        return {"ok":True}

class Listing(BaseModel):
    serial:int=Field(gt=0)
    price:int=Field(ge=0,le=1000000)

@app.get("/market")
def market(authorization:str=Header("")):
    with closing(bot.connect()) as db:
        user=identity(db,authorization)
        return [dict(serial=a,name=g,variant=v,price=p,seller=h or n or "Участник",mine=u==user,ref=r)
            for a,g,v,p,h,n,u,r in db.execute("""SELECT awards.id,gift,variant,price,usernames.handle,identities.name,seller,ref
            FROM listings JOIN awards ON awards.id=listings.award AND awards.account=seller
            JOIN upgrades ON upgrades.award=awards.id LEFT JOIN identities ON identities.account=seller
            LEFT JOIN usernames ON usernames.target=seller ORDER BY price,awards.id""")]

@app.post("/market/list")
def list_gift(data:Listing,authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        user=identity(db,authorization)
        if not db.execute("UPDATE awards SET stars=stars WHERE id=? AND account=? AND EXISTS(SELECT 1 FROM upgrades WHERE award=awards.id)",(data.serial,user)).rowcount:
            raise HTTPException(403)
        db.execute("DELETE FROM listings WHERE award=?",(data.serial,))
        if data.price:
            db.execute("INSERT INTO listings VALUES(?,?,?,?)",(data.serial,user,data.price,secrets.token_hex(16)))
        return {"ok":True}

class Order(BaseModel):
    ref:str=Field(pattern="^[0-9a-f]{32}$")

@app.post("/market/buy")
def purchase(data:Order,authorization:str=Header("")):
    with closing(bot.connect()) as db,db:
        user=identity(db,authorization)
        if not db.execute("UPDATE accounts SET owner=owner WHERE id=?",(user,)).rowcount: raise HTTPException(403)
        row=db.execute("DELETE FROM listings WHERE ref=? AND seller<>? RETURNING award,seller,price",(data.ref,user)).fetchone()
        if not row: raise HTTPException(409)
        serial,seller,price=row
        balance=db.execute("SELECT COALESCE(SUM(stars),0) FROM awards WHERE account=?",(user,)).fetchone()[0]
        if balance<price: raise HTTPException(402)
        old=db.execute("SELECT stars FROM awards WHERE id=? AND account=?",(serial,seller)).fetchone()
        if not old or not db.execute("UPDATE awards SET account=?,stars=0 WHERE id=? AND account=?",(user,serial,seller)).rowcount:
            raise HTTPException(409)
        for account,delta in [(user,-price),(seller,price+old[0])]:
            db.execute("INSERT INTO awards(actor,account,stars,gift,created) VALUES(?,?,?,NULL,?)",(user,account,delta,int(time.time())))
        return {"ok":True}
