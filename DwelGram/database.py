"""PostgreSQL connection for a persistent hosted installation."""
import os
import re
import threading
import psycopg
from psycopg.rows import dict_row

ready = False
init_lock = threading.Lock()

SCHEMA = """
CREATE TABLE IF NOT EXISTS accounts(id TEXT PRIMARY KEY, owner BIGINT, prefix TEXT, UNIQUE(owner,prefix));
CREATE TABLE IF NOT EXISTS reservations(number TEXT PRIMARY KEY, proof TEXT NOT NULL, expires BIGINT NOT NULL);
    CREATE TABLE IF NOT EXISTS identities(account TEXT PRIMARY KEY REFERENCES accounts(id), name TEXT, avatar TEXT);
    CREATE TABLE IF NOT EXISTS credentials(account TEXT PRIMARY KEY REFERENCES accounts(id), salt BYTEA, verifier BYTEA);
CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY, account TEXT, expires BIGINT);
CREATE TABLE IF NOT EXISTS devprompt(owner BIGINT PRIMARY KEY, expires BIGINT);
    CREATE TABLE IF NOT EXISTS codes(ticket TEXT PRIMARY KEY, account TEXT UNIQUE, verifier TEXT NOT NULL, expires BIGINT, remaining INTEGER);
    CREATE TABLE IF NOT EXISTS warnings(target TEXT PRIMARY KEY, kind TEXT NOT NULL, subject TEXT NOT NULL, actor TEXT NOT NULL, created BIGINT NOT NULL);
    CREATE TABLE IF NOT EXISTS approvals(ticket TEXT PRIMARY KEY, account TEXT, expires BIGINT, approved INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS collectibles(serial BIGSERIAL PRIMARY KEY, account TEXT UNIQUE, animation TEXT);
CREATE TABLE IF NOT EXISTS awards(id BIGSERIAL PRIMARY KEY, actor TEXT, account TEXT, stars INTEGER, gift TEXT, created BIGINT);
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
    CREATE TABLE IF NOT EXISTS gramledger(id BIGSERIAL PRIMARY KEY, account TEXT NOT NULL, amount BIGINT NOT NULL, gift TEXT NOT NULL, serial BIGINT NOT NULL, created BIGINT NOT NULL);
    CREATE INDEX IF NOT EXISTS gram_by_owner ON gramledger(account,id);
    CREATE TABLE IF NOT EXISTS gramlistings(ref TEXT PRIMARY KEY, cents BIGINT NOT NULL);
    CREATE TABLE IF NOT EXISTS storeorders(buyer TEXT, receipt TEXT, award BIGINT, PRIMARY KEY(buyer,receipt));
    CREATE TABLE IF NOT EXISTS bids(ref TEXT, buyer TEXT, amount INTEGER, ticket TEXT UNIQUE, PRIMARY KEY(ref,buyer));
    CREATE TABLE IF NOT EXISTS listings(award BIGINT PRIMARY KEY, seller TEXT, price INTEGER, ref TEXT UNIQUE);
    CREATE TABLE IF NOT EXISTS emoji_status(account TEXT PRIMARY KEY, emoji TEXT);
    CREATE TABLE IF NOT EXISTS quotes(message BIGINT PRIMARY KEY, original BIGINT);
    CREATE TABLE IF NOT EXISTS spaces(address TEXT PRIMARY KEY, creator TEXT, reply TEXT);
CREATE TABLE IF NOT EXISTS members(address TEXT, account TEXT, PRIMARY KEY(address,account));
CREATE TABLE IF NOT EXISTS messages(id BIGSERIAL PRIMARY KEY, sender TEXT, recipient TEXT, body TEXT, sent BIGINT);
CREATE TABLE IF NOT EXISTS deliveries(message BIGINT PRIMARY KEY REFERENCES messages(id) ON DELETE CASCADE, kind TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS voices(message BIGINT PRIMARY KEY REFERENCES messages(id) ON DELETE CASCADE, audio BYTEA NOT NULL);
    CREATE TABLE IF NOT EXISTS photos(message BIGINT PRIMARY KEY REFERENCES messages(id) ON DELETE CASCADE, jpeg BYTEA NOT NULL);
CREATE INDEX IF NOT EXISTS received ON messages(recipient,id);
CREATE INDEX IF NOT EXISTS sent_by ON messages(sender,id);
"""


class Database:
    row_factory = None

    def __init__(self):
        global ready
        self.db = psycopg.connect(os.environ["DATABASE_URL"],connect_timeout=8)
        if not ready:
            with init_lock:
                if not ready:
                    self.db.execute(SCHEMA)
                    self.db.commit()
                    ready = True

    def execute(self, sql, args=()):
        if "INSERT OR IGNORE INTO" in sql:
            sql = sql.replace("INSERT OR IGNORE INTO","INSERT INTO")+" ON CONFLICT DO NOTHING"
        sql = re.sub(r":([a-z]+)",r"%(\1)s",sql) if isinstance(args,dict) else sql.replace("?","%s")
        cursor = self.db.cursor(row_factory=dict_row if self.row_factory else None)
        return cursor.execute(sql,args)

    def close(self):
        self.db.close()

    def __enter__(self):
        return self

    def __exit__(self, kind, value, trace):
        if kind:
            self.db.rollback()
        else:
            self.db.commit()
