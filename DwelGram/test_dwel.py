import os
import re
import tempfile
import unittest
from unittest.mock import patch
from fastapi.testclient import TestClient
import bot
import server


class DwelTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = patch.dict(os.environ, DWEL_DB=tmp.name+"/test.db")
        env.start()
        self.addCleanup(env.stop)
        api = patch.object(bot, "telegram")
        self.telegram = api.start()
        self.addCleanup(api.stop)
        self.client = TestClient(server.app)
        self.db = bot.connect()
        self.addCleanup(self.db.close)
        server.rates.clear()
        server.pending.clear()

    def number(self, owner, prefix="+888"):
        return bot.screen(self.db, owner, prefix)[0].splitlines()[1]

    def code(self, owner, number):
        self.assertEqual(self.client.post("/code",json=dict(number=number)).status_code,200)
        params = self.telegram.call_args.kwargs
        self.assertEqual(params["chat_id"],owner)
        return re.search(r"— (\d{6})", params["text"])[1]

    def auth(self, owner):
        number = self.number(owner)
        fields = dict(number=number,code=self.code(owner,number))
        token = self.client.post("/login",json=fields).json()["token"]
        self.assertEqual(self.client.post("/login",json=fields).status_code,401)
        return {"Authorization":"Bearer "+token}

    def test_menu(self):
        bot.handle(self.db, {"message":{"text":"/start","chat":{"id":10,"type":"private"}}})
        rows = self.telegram.call_args.kwargs["reply_markup"]["inline_keyboard"]
        self.assertEqual([b["callback_data"] for row in rows for b in row],["numbers","donate","stars"])
        for prefix in bot.PREFIXES:
            n = self.number(10,prefix)
            self.assertTrue(n.startswith(prefix+"-DG-"))
            self.assertEqual(n,self.number(10,prefix))

    def test_group(self):
        bot.handle(self.db, {"message":{"chat":{"id":10,"type":"group"}}})
        self.telegram.assert_not_called()

    def test_attempts(self):
        n = self.number(1)
        code = self.code(1,n)
        self.assertEqual(self.client.post("/code",json=dict(number=n)).status_code,429)
        for value in [f"{(int(code)+1)%1000000:06}"]*5 + [code]:
            self.assertEqual(self.client.post("/login",json=dict(number=n,code=value)).status_code,401)

    def test_expiry(self):
        n = self.number(2)
        code = self.code(2,n)
        server.pending[n][1] = 0
        self.assertEqual(self.client.post("/login",json=dict(number=n,code=code)).status_code,401)

    def test_chat(self):
        a,b,c = [self.auth(i) for i in range(3)]
        data = dict(number=self.number(1),body="Привет")
        self.assertEqual(self.client.post("/messages",headers=a,json=data).status_code,200)
        for headers in [a,b]:
            msg = self.client.get("/messages",headers=headers).json()[0]
            self.assertEqual(msg["sender"], self.number(0))
            self.assertEqual(msg["body"], "Привет")
        self.assertEqual(self.client.get("/messages",headers=c).json(),[])
        self.assertEqual(self.client.get("/messages").status_code,401)

    def test_owner(self):
        admin, other = self.auth(12345), self.auth(67890)
        n = self.number(12345)
        with patch.dict(os.environ, DWEL_ADMIN_ID="12345", DWEL_ADMIN_PREFIX="+888"):
            self.assertEqual(self.client.get("/profile",headers=admin).json(),
                             dict(number=n,title="Разработчик",canAdmin=True))
            public = self.client.get("/profile",headers=other,params={"number":n})
            self.assertEqual(public.json(),dict(number=n,title="Разработчик",canAdmin=False))
            self.assertEqual(self.client.get("/admin/stats",headers=other,params={"number":n}).status_code,403)
            self.assertEqual(self.client.get("/admin/stats",headers=admin).json(),dict(accounts=2,messages=0))
            self.assertEqual(self.client.get("/profile").status_code,401)
            self.assertEqual(self.client.get("/admin/stats").status_code,401)
            private = self.number(12345,"+380")
            self.assertIsNone(self.client.get("/profile",headers=other,params={"number":private}).json()["title"])
            os.environ["DWEL_ADMIN_ID"] = ""
            self.assertEqual(self.client.get("/admin/stats",headers=admin).status_code,403)
            self.assertIsNone(self.client.get("/profile",headers=admin).json()["title"])

    def test_id_private(self):
        for kind in ("private", "group"):
            bot.handle(self.db, {"message":{"text":"/id","chat":{"id":44,"type":kind}}})
        self.telegram.assert_called_once_with("sendMessage",chat_id=44,text="Твой Telegram ID — 44")
