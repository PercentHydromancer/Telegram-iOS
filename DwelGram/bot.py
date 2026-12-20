import hashlib
import os
import secrets
import sqlite3
import time
import httpx

PREFIXES = ("+7", "+380", "+888")
HOME = ("Добро пожаловать в DwelGram!\n\nЧтобы войти, выберите «Номера». Введите полученный номер в приложении и подтвердите вход здесь.\n\nБот не запрашивает коды Telegram или SMS.",[[("💙 Донат","donate"),("⭐ Звёзды","stars")],[("Номера","numbers"),("Настройки","settings")]])
BACK = [[("‹ В меню", "home")]]


def connect():
    if os.getenv("DATABASE_URL"):
        from database import Database
        return Database()
    db = sqlite3.connect(os.getenv("DWEL_DB", "dwel.db"), timeout=10)
    db.executescript("""
    CREATE TABLE IF NOT EXISTS accounts(
      id TEXT PRIMARY KEY, owner INTEGER, prefix TEXT, UNIQUE(owner,prefix));
    CREATE TABLE IF NOT EXISTS reservations(number TEXT PRIMARY KEY, proof TEXT NOT NULL, expires BIGINT NOT NULL);
    CREATE TABLE IF NOT EXISTS identities(account TEXT PRIMARY KEY REFERENCES accounts(id), name TEXT, avatar TEXT);
    CREATE TABLE IF NOT EXISTS credentials(account TEXT PRIMARY KEY, salt BLOB, verifier BLOB);
    CREATE TABLE IF NOT EXISTS sessions(
      token TEXT PRIMARY KEY, account TEXT, expires INTEGER);
    CREATE TABLE IF NOT EXISTS devprompt(owner BIGINT PRIMARY KEY, expires BIGINT);
    CREATE TABLE IF NOT EXISTS approvals(
      ticket TEXT PRIMARY KEY, account TEXT, expires INTEGER, approved INTEGER DEFAULT 0);
    CREATE TABLE IF NOT EXISTS collectibles(
      serial INTEGER PRIMARY KEY AUTOINCREMENT, account TEXT UNIQUE, animation TEXT);
    CREATE TABLE IF NOT EXISTS awards(
      id INTEGER PRIMARY KEY, actor TEXT, account TEXT, stars INTEGER, gift TEXT, created INTEGER);
    CREATE INDEX IF NOT EXISTS awards_by_account ON awards(account);
    CREATE TABLE IF NOT EXISTS visibility(account TEXT PRIMARY KEY, birthday TEXT, bio TEXT, online TEXT);
    CREATE TABLE IF NOT EXISTS activity(account TEXT PRIMARY KEY, seen BIGINT);
    CREATE TABLE IF NOT EXISTS accepted_calls(message BIGINT PRIMARY KEY, joined BIGINT);
    CREATE TABLE IF NOT EXISTS badges(address TEXT PRIMARY KEY, actor TEXT);
    CREATE TABLE IF NOT EXISTS botkeys(address TEXT PRIMARY KEY, fingerprint TEXT UNIQUE, label TEXT);
    CREATE TABLE IF NOT EXISTS usernames(handle TEXT PRIMARY KEY, target TEXT UNIQUE, assigned INTEGER);
    CREATE TABLE IF NOT EXISTS details(account TEXT PRIMARY KEY, surname TEXT, bio TEXT, handle TEXT UNIQUE, birthday TEXT, accent TEXT, channel TEXT, automation TEXT);
    CREATE TABLE IF NOT EXISTS upgrades(award BIGINT PRIMARY KEY, variant TEXT);
    CREATE TABLE IF NOT EXISTS userids(account TEXT PRIMARY KEY, uid BIGINT UNIQUE NOT NULL);
    CREATE TABLE IF NOT EXISTS miniapps(address TEXT PRIMARY KEY, url TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS giftlinks(award BIGINT PRIMARY KEY, code TEXT UNIQUE NOT NULL);
    CREATE TABLE IF NOT EXISTS gramledger(id INTEGER PRIMARY KEY, account TEXT NOT NULL, amount BIGINT NOT NULL, gift TEXT NOT NULL, serial BIGINT NOT NULL, created BIGINT NOT NULL);
    CREATE INDEX IF NOT EXISTS gram_by_owner ON gramledger(account,id);
    CREATE TABLE IF NOT EXISTS gramlistings(ref TEXT PRIMARY KEY, cents BIGINT NOT NULL);
    CREATE TABLE IF NOT EXISTS storeorders(buyer TEXT, receipt TEXT, award BIGINT, PRIMARY KEY(buyer,receipt));
    CREATE TABLE IF NOT EXISTS bids(ref TEXT, buyer TEXT, amount INTEGER, ticket TEXT UNIQUE, PRIMARY KEY(ref,buyer));
    CREATE TABLE IF NOT EXISTS listings(award BIGINT PRIMARY KEY, seller TEXT, price INTEGER, ref TEXT UNIQUE);
    CREATE TABLE IF NOT EXISTS emoji_status(account TEXT PRIMARY KEY, emoji TEXT);
    CREATE TABLE IF NOT EXISTS quotes(message BIGINT PRIMARY KEY, original BIGINT);
    CREATE TABLE IF NOT EXISTS spaces(address TEXT PRIMARY KEY, creator TEXT, reply TEXT);
    CREATE TABLE IF NOT EXISTS members(address TEXT, account TEXT, PRIMARY KEY(address,account));
    CREATE TABLE IF NOT EXISTS deliveries(message BIGINT PRIMARY KEY REFERENCES messages(id) ON DELETE CASCADE, kind TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS voices(message BIGINT PRIMARY KEY REFERENCES messages(id) ON DELETE CASCADE, audio BYTEA NOT NULL);
    CREATE TABLE IF NOT EXISTS photos(
      message INTEGER PRIMARY KEY, jpeg BLOB NOT NULL);
    CREATE TABLE IF NOT EXISTS messages(
      id INTEGER PRIMARY KEY AUTOINCREMENT, sender TEXT, recipient TEXT, body TEXT, sent INTEGER);
    CREATE TRIGGER IF NOT EXISTS remove_voice AFTER DELETE ON messages BEGIN DELETE FROM voices WHERE message=OLD.id; END;
    CREATE TRIGGER IF NOT EXISTS remove_quote AFTER DELETE ON messages BEGIN DELETE FROM quotes WHERE message=OLD.id OR original=OLD.id; END;
    CREATE TRIGGER IF NOT EXISTS remove_photo AFTER DELETE ON messages
    BEGIN DELETE FROM photos WHERE message=OLD.id; END;
    """)
    return db


def screen(db, owner, action):
    if action=="settings":
        return f"Настройки DwelGram · ваш Telegram ID {owner}", [[("Разработчик","dev")]]+BACK
    if action == "numbers":
        return ("Выбери внутренний номер DwelGram. Он работает только внутри приложения.",
                [[(p if p != "+888" else "+888 · Анонимный", p)] for p in PREFIXES] + BACK)
    if action in PREFIXES:
        with db:
            while True:
                number = action + str(secrets.randbelow(90000000)+10000000)
                db.execute("INSERT OR IGNORE INTO accounts VALUES(?,?,?)", (number,owner,action))
                row = db.execute("SELECT id FROM accounts WHERE owner=? AND prefix=?", (owner,action)).fetchone()
                if row:
                    break
        note = "Собеседник видит только внутренний номер. Бот хранит связь с Telegram ID."
        return (f"Твой номер DwelGram\n{row[0]}\n\nВведи его в приложении и подтверди вход здесь.\n{note}",
                [[("‹ Номера","numbers")]] + BACK)
    if action == "donate":
        return "Спасибо за поддержку 💙 Приём донатов пока отключён.", BACK
    if action == "stars":
        rows = db.execute("""SELECT accounts.id,coalesce(sum(awards.stars),0) FROM accounts
            LEFT JOIN awards ON accounts.id=awards.account WHERE accounts.owner=? GROUP BY accounts.id""",(owner,))
        return "⭐ Звёзды DwelGram\n" + ("\n".join(f"{n} · {v}" for n,v in rows) or "Сначала выбери номер."), BACK
    return HOME


def telegram(method, **params):
    token = os.environ["BOT_TOKEN"]
    result = httpx.post(f"https://api.telegram.org/bot{token}/{method}", json=params, timeout=40).json()
    if not result.get("ok"):
        raise RuntimeError("Telegram API: " + str(result.get("error_code")))
    return result["result"]


def handle(db, update):
    query = update.get("callback_query", {})
    msg = query.get("message") or update.get("message", {})
    chat = msg.get("chat", {})
    if chat.get("type") != "private":
        return
    if not query and msg.get("text") == "/id":
        telegram("sendMessage", chat_id=chat["id"], text=f"Твой Telegram ID — {chat['id']}")
        return
    if query:
        if query["from"]["id"] != chat["id"]:
            return
        telegram("answerCallbackQuery", callback_query_id=query["id"])
    owner=chat["id"]
    if query.get("data")=="dev":
        if str(owner)!=os.getenv("DWEL_ADMIN_ID") or not os.getenv("DWEL_DEV_PASSWORD"):
            telegram("sendMessage",chat_id=owner,text="Доступ только для владельца DwelGram.")
            return
        with db:
            db.execute("DELETE FROM devprompt WHERE owner=?",(owner,))
            db.execute("INSERT INTO devprompt VALUES(?,?)",(owner,int(time.time())+120))
        telegram("sendMessage",chat_id=owner,text="Введите отдельный пароль разработчика DwelGram. Не отправляйте коды или пароль Telegram.")
        return
    if not query and str(owner)==os.getenv("DWEL_ADMIN_ID") and not msg.get("text","").startswith("/"):
        with db:
            pending=db.execute("DELETE FROM devprompt WHERE owner=? AND expires>? RETURNING owner",(owner,int(time.time()))).fetchone()
        if pending:
            try: telegram("deleteMessage",chat_id=owner,message_id=msg["message_id"])
            except Exception: pass
            pin=os.getenv("DWEL_DEV_PASSWORD","")
            if not pin or not secrets.compare_digest(pin.encode(),msg.get("text","").encode()):
                telegram("sendMessage",chat_id=owner,text="Пароль не подходит.")
                return
            with db:
                if db.execute("INSERT OR IGNORE INTO accounts VALUES(?,?,?)",("+888888",owner,"dev")).rowcount:
                    db.execute("INSERT INTO awards(actor,account,stars,gift,created) VALUES(?,?,?,NULL,?)",("+888888","+888888",99999999,int(time.time())))
                if not db.execute("SELECT 1 FROM accounts WHERE id=? AND owner=?",("+888888",owner)).fetchone():
                    raise RuntimeError("Owner changed")
            url=os.getenv("DWEL_IPA_URL","")
            text="Номер разработчика +888 888. Подтвердите вход в этом чате."
            if url.startswith("https://"):text+="\nСкачать IPA · "+url
            telegram("sendMessage",chat_id=owner,text=text,protect_content=True)
            return
    if query.get("data","").startswith("allow:"):
        with db:
            changed = db.execute("""UPDATE approvals SET approved=1
                WHERE substr(ticket,1,48)=? AND expires>? AND approved=0
                AND account IN (SELECT id FROM accounts WHERE owner=?)""",
                (query["data"][6:],time.time(),chat["id"])).rowcount
        telegram("editMessageText", chat_id=chat["id"], message_id=msg["message_id"],
                 text="Вход подтверждён. Вернись в DwelGram." if changed else "Запрос недействителен.")
        return
    action=query.get("data")
    if not query:
        parts=msg.get("text","").strip().split()
        command=parts[0].split("@")[0].lower() if parts else ""
        commands={"/start":"home","/help":"home","/settings":"settings","/numbers":"numbers","/stars":"stars","/donate":"donate"}
        if command not in commands:
            telegram("sendMessage",chat_id=owner,text="Откройте меню командой /start или получите номер через /numbers.")
            return
        action=commands[command]
    content, rows = screen(db, chat["id"], action)
    params = dict(chat_id=chat["id"], text=content, reply_markup={"inline_keyboard":[
        [dict(text=t, callback_data=a) for t,a in row] for row in rows]})
    if action in PREFIXES:
        number=content.splitlines()[1]
        params["reply_markup"]["inline_keyboard"].insert(0,[{"text":"Скопировать номер","copy_text":{"text":number}}])
        params["text"]=content.replace(number,"<code>"+number+"</code>")
        params["parse_mode"]="HTML"
    if query:
        telegram("editMessageText", message_id=msg["message_id"], **params)
    else:
        telegram("sendMessage", **params)


if __name__ == "__main__":
    if not os.getenv("BOT_TOKEN"):
        raise SystemExit("Задай BOT_TOKEN")
    db = connect()
    offset = 0
    while True:
        try:
            for update in telegram("getUpdates", offset=offset, timeout=25,
                                   allowed_updates=["message","callback_query"]):
                offset = update["update_id"] + 1
                handle(db, update)
        except Exception as error:
            print("Ошибка бота", type(error).__name__, flush=True)
            time.sleep(3)


def reserve(db,prefix):
    now = int(time.time())
    db.execute("DELETE FROM reservations WHERE expires<=?",(now,))
    for _ in range(16):
        number = prefix + str(secrets.randbelow(90000000)+10000000)
        if db.execute("SELECT 1 FROM accounts WHERE id=?",(number,)).fetchone():
            continue
        proof = secrets.token_urlsafe(32)
        if db.execute("INSERT OR IGNORE INTO reservations VALUES(?,?,?)",
                      (number,hashlib.sha256(proof.encode()).hexdigest(),now+1800)).rowcount:
            return dict(number=number,proof=proof)
    raise RuntimeError("Number pool busy")
