import html
import re
import hashlib
import os
import secrets
import sqlite3
import time
import httpx

PREFIXES = ("+7", "+380", "+888")
HOME = ("Добро пожаловать в DwelGram!\n\nЧтобы войти, выберите «Номера». Введите полученный номер в приложении. Бот пришлёт одноразовый код DwelGram.\n\nБот не запрашивает коды Telegram или SMS.",[[("💙 Донат","donate"),("⭐ Звёзды","stars")],[("Номера","numbers"),("Настройки","settings")]])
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
    CREATE TABLE IF NOT EXISTS codes(ticket TEXT PRIMARY KEY, account TEXT UNIQUE, verifier TEXT NOT NULL, expires BIGINT, remaining INTEGER);
    CREATE TABLE IF NOT EXISTS warnings(target TEXT PRIMARY KEY, kind TEXT NOT NULL, subject TEXT NOT NULL, actor TEXT NOT NULL, created BIGINT NOT NULL);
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


def is_owner(owner):
    if not owner:
        return False
    # This binding applies only to the owner's hosted service. Other installations
    # must explicitly configure their own Telegram user id.
    if os.getenv("RENDER_SERVICE_ID") == "srv-dcj6a9btqb8s73benm00":
        fingerprint=hashlib.sha256(("DwelGram owner/"+str(owner)).encode()).hexdigest()
        return secrets.compare_digest(fingerprint,"25784a87f8bb9afc561e43b84106aafeacbade113733e85082419b9c84b3017f")
    return str(owner)==os.getenv("DWEL_ADMIN_ID","")


def unique_number(db,owner,digits):
    if not is_owner(owner) or not re.fullmatch(r"[0-9]{3,7}",digits):
        return "Этот номер недоступен.",BACK
    number="+888"+digits
    developer=digits=="888"
    prefix="dev" if developer else "short:"+digits
    with db:
        created=db.execute("INSERT OR IGNORE INTO accounts VALUES(?,?,?)",(number,owner,prefix)).rowcount
        if not db.execute("SELECT 1 FROM accounts WHERE id=? AND owner=? AND prefix=?",(number,owner,prefix)).fetchone():
            return "Номер занят. Владелец не изменён.",BACK
        if created and developer:
            db.execute("INSERT INTO awards(actor,account,stars,gift,created) VALUES(?,?,?,NULL,?)",(number,number,99999999,int(time.time())))
    title="Разработчик DwelGram" if developer else "Уникальный номер DwelGram"
    url=os.getenv("DWEL_IPA_URL","") if developer else ""
    link="\nСкачать IPA · "+url if url.startswith("https://") else ""
    return title+"\n+888 "+digits+"\nВведите этот номер в DwelGram. Код входа придёт сюда."+link,[[("‹ Номера","numbers")]]+BACK


def screen(db, owner, action):
    if action in ("dev","short") or action.startswith("short:"):
        if not is_owner(owner):
            return "Доступ только для владельца DwelGram.",BACK
        if action=="short":
            return "Выберите +888 888 для доступа разработчика или отправьте /short и от 3 до 7 цифр, например /short 1234.",[[("+888 888","dev")]]+BACK
        return unique_number(db,owner,"888" if action=="dev" else action[6:])
    if action=="settings":
        return f"Настройки DwelGram · ваш Telegram ID {owner}", ([[("Разработчик","dev")]] if is_owner(owner) else [])+BACK
    if action == "numbers":
        buttons=[[(p,p)] for p in ("+7","+380")]
        if is_owner(owner):
            buttons.extend([[("+888 · Анонимный","+888")],[("Короткий номер","short")]])
        return "Выберите внутренний номер DwelGram.",buttons+BACK
    if action in PREFIXES:
        if action=="+888" and not is_owner(owner):
            return "Выдача +888 доступна только владельцу DwelGram.",BACK
        with db:
            while True:
                number = action + str(secrets.randbelow(90000000)+10000000)
                db.execute("INSERT OR IGNORE INTO accounts VALUES(?,?,?)", (number,owner,action))
                row = db.execute("SELECT id FROM accounts WHERE owner=? AND prefix=?", (owner,action)).fetchone()
                if row:
                    break
        note = "Собеседник видит только внутренний номер. Бот хранит связь с Telegram ID."
        return (f"Твой номер DwelGram\n{row[0]}\n\nВведите его в приложении. Код DwelGram придёт сюда.\n{note}",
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
    result = httpx.post(f"https://api.telegram.org/bot{token}/{method}", json=params, timeout=4 if method=="answerCallbackQuery" else 40).json()
    if not result.get("ok"):
        # A delayed acknowledgement must not prevent processing the actual action.
        if result.get("error_code")==400:
            description=str(result.get("description","")).lower()
            if method=="answerCallbackQuery" and ("query is too old" in description or "query id is invalid" in description):
                return False
            if method=="editMessageText" and "message is not modified" in description:
                return True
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
        try:
            telegram("answerCallbackQuery", callback_query_id=query["id"])
        except (httpx.TimeoutException,httpx.NetworkError):
            # Telegram may have received the acknowledgement before a timeout.
            pass
    owner=chat["id"]
    if query.get("data","").startswith("allow:"):
        telegram("editMessageText",chat_id=owner,message_id=msg["message_id"],text="Запросите новый код входа в приложении DwelGram.")
        return
    action=query.get("data") or "home"
    if not query:
        parts=msg.get("text","").strip().split()
        command=parts[0].split("@")[0].lower() if parts else ""
        commands={"/start":"home","/help":"home","/settings":"settings","/numbers":"numbers","/stars":"stars","/donate":"donate"}
        if command=="/short" and is_owner(owner):
            commands[command]="short:"+parts[1] if len(parts)==2 else "short"
        if command not in commands:
            telegram("sendMessage",chat_id=owner,text="Откройте меню командой /start или получите номер через /numbers.")
            return
        action=commands[command]
    content, rows = screen(db, chat["id"], action)
    params = dict(chat_id=chat["id"], text=content, reply_markup={"inline_keyboard":[
        [dict(text=t, callback_data=a) for t,a in row] for row in rows]})
    if action in PREFIXES or action=="dev" or action.startswith("short:"):
        lines=content.splitlines()
        if len(lines)>1 and lines[1].startswith("+"):
            label=lines[1]
            number=label.replace(" ","")
            params["reply_markup"]["inline_keyboard"].insert(0,[{"text":"Скопировать номер","copy_text":{"text":number}}])
            params["text"]=html.escape(content).replace(label,"<code>"+label+"</code>",1)
            params["parse_mode"]="HTML"
            params["protect_content"]=True
    if query:
        params.pop("protect_content",None)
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
