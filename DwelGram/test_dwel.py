import os
import re
import tempfile
import unittest
from unittest.mock import patch
from fastapi.testclient import TestClient
import bot
import server


class TelegramDelivery(unittest.TestCase):
    @patch.dict(os.environ,BOT_TOKEN="mock")
    @patch("bot.httpx.post")
    def test_slow_callback_and_repeated_edit(self,post):
        post.return_value.json.return_value={"ok":False,"error_code":400,"description":"Bad Request: query is too old and response timeout expired or query ID is invalid"}
        self.assertFalse(bot.telegram("answerCallbackQuery",callback_query_id="test"))
        with self.assertRaises(RuntimeError):bot.telegram("sendMessage")
        post.return_value.json.return_value={"ok":False,"error_code":400,"description":"Bad Request: message is not modified"}
        self.assertTrue(bot.telegram("editMessageText"))
        post.return_value.json.return_value={"ok":False,"error_code":401}
        with self.assertRaises(RuntimeError):bot.telegram("answerCallbackQuery")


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


    def number(self, owner, prefix="+7"):
        return bot.screen(self.db, owner, prefix)[0].splitlines()[1]

    def ticket(self, owner, number):
        response=self.client.post("/approve",json=dict(number=number)).json()
        self.assertEqual(response["mode"],"code")
        params = self.telegram.call_args.kwargs
        self.assertEqual(params["chat_id"],owner)
        self.assertNotIn("reply_markup",params)
        self.code=re.search(r"<code>([0-9]{6})</code>",params["text"])[1]
        return response["ticket"]

    def verified(self,owner,number):
        fields=dict(number=number,ticket=self.ticket(owner,number))
        self.assertEqual(self.client.post("/login",json=fields).status_code,401)
        result=self.client.post("/code",json=dict(**fields,code=self.code)).json()
        return dict(number=number,ticket=result["ticket"])

    def auth(self, owner):
        number = self.number(owner)
        fields=self.verified(owner,number)
        token = self.client.post("/login",json=fields).json()["token"]
        self.assertEqual(self.client.post("/login",json=fields).status_code,401)
        return {"Authorization":"Bearer "+token}

    @patch.dict(os.environ,DWEL_ADMIN_ID="10")
    def test_menu(self):
        bot.handle(self.db, {"message":{"text":"/start","chat":{"id":10,"type":"private"}}})
        rows = self.telegram.call_args.kwargs["reply_markup"]["inline_keyboard"]
        self.assertEqual([b["callback_data"] for row in rows for b in row],["donate","stars","numbers","settings"])
        for prefix in bot.PREFIXES:
            n = self.number(10,prefix)
            self.assertRegex(n, re.escape(prefix)+r"[0-9]{8}$")
            self.assertEqual(n,self.number(10,prefix))

    def test_grams_and_ownership(self):
        a,b=self.auth(10),self.auth(11)
        def post(path,h,**values):return self.client.post("/"+path,headers=h,json=values)
        def get(path,h):return self.client.get("/"+path,headers=h).json()
        self.assertEqual(get("gram",a),dict(opening=1000,cents=1000,entries=[]))
        self.assertEqual(self.client.get("/gram").status_code,401)
        self.assertEqual(get("profile",b)["gramCents"],1000)
        order=dict(receipt="1"*36,number=self.number(10),gift="Ginger Cookie")
        first=post("gifts/buy-gram",a,**order).json()
        self.assertEqual(first,post("gifts/buy-gram",a,**order).json())
        me=get("profile",a)
        self.assertEqual((me["stars"],me["gramCents"]),(0,970))
        self.assertEqual(me["ordinary"][0]["code"],first["code"])
        self.assertEqual(post("gifts/upgrade",a,gift=order["gift"],serial=first["serial"]).status_code,200)
        self.assertEqual(get("profile",a)["ordinary"],[])
        for accept,price,expected in [(False,360,409),(True,9999,402),(True,360,200)]:
            self.assertEqual(post("market/list",a,serial=first["serial"],price=price,acceptGram=accept).status_code,200)
            listing=get("market",b)[0]
            self.assertEqual(listing["gramPrice"],server.gram_quote(price) if accept else None)
            self.assertEqual(post("market/buy-gram",b,ref=listing["ref"]).status_code,expected)
            if expected!=200:
                self.assertEqual(get("market",b),[listing])
                self.assertEqual(get("gram",b)["cents"],1000)
        self.assertEqual(post("market/buy-gram",b,ref=listing["ref"]).status_code,409)
        self.assertEqual(get("gram",a)["cents"],1670)
        self.assertEqual(get("gram",b)["cents"],300)
        self.assertEqual(len(get("gram",a)["entries"]),2)
        self.assertEqual(get("profile",a)["stars"],0)
        self.assertEqual(get("profile",b)["stars"],0)
        self.assertTrue(post("gifts/info",b,ref=first["code"]).json()["mine"])
        self.assertNotIn("gramCents",self.client.get("/profile",headers=a,params={"number":self.number(11)}).json())

    def test_bot_commands_and_copy(self):
        msg=dict(chat=dict(id=14,type="private"),message_id=1,text="/numbers")
        bot.handle(self.db,{"message":msg})
        self.assertIn("номер",self.telegram.call_args.kwargs["text"])
        bot.handle(self.db,{"callback_query":dict(message=msg,data="+7",id="query",**{"from":{"id":14}})})
        answer=self.telegram.call_args.kwargs
        self.assertEqual(answer["reply_markup"]["inline_keyboard"][0][0]["copy_text"]["text"],self.number(14))
        msg["text"]="Привет"
        bot.handle(self.db,{"message":msg})
        self.assertNotIn("reply_markup",self.telegram.call_args.kwargs)
        msg["text"]="/start referral"
        bot.handle(self.db,{"message":msg})
        self.assertIn("reply_markup",self.telegram.call_args.kwargs)

    def test_buttons_after_cold_start(self):
        self.telegram.side_effect=[bot.httpx.ReadTimeout("cold start"),True]
        msg=dict(chat=dict(id=14,type="private"),message_id=1)
        bot.handle(self.db,{"callback_query":dict(message=msg,data="numbers",id="query",**{"from":{"id":14}})})
        self.assertEqual(self.telegram.call_args.args[0],"editMessageText")
        self.assertIn("+380",str(self.telegram.call_args.kwargs["reply_markup"]))
        self.assertNotIn("+888",str(self.telegram.call_args.kwargs["reply_markup"]))

    def test_group(self):
        bot.handle(self.db, {"message":{"chat":{"id":10,"type":"group"}}})
        self.telegram.assert_not_called()

    def test_approval(self):
        n = self.number(1)
        fields = dict(number=n,ticket=self.ticket(1,n))
        self.assertEqual(self.client.post("/approve",json=dict(number=n)).status_code,429)
        wrong="000000" if self.code!="000000" else "111111"
        self.assertEqual(self.client.post("/code",json=dict(**fields,code=wrong)).status_code,401)
        self.assertEqual(self.client.post("/login",json=fields).status_code,401)
        verified=self.client.post("/code",json=dict(**fields,code=self.code)).json()
        self.assertEqual(self.client.post("/code",json=dict(**fields,code=self.code)).status_code,410)
        self.assertNotEqual(fields["ticket"],verified["ticket"])
        with self.db:
            self.db.execute("UPDATE approvals SET expires=0")
        self.assertEqual(self.client.post("/login",json=dict(number=n,ticket=verified["ticket"])).status_code,401)

    def test_attempts_and_expiration(self):
        n=self.number(10)
        fields=dict(number=n,ticket=self.ticket(10,n))
        wrong="000000" if self.code!="000000" else "111111"
        for status in (401,401,401,401,429):
            self.assertEqual(self.client.post("/code",json=dict(**fields,code=wrong)).status_code,status)
        self.assertEqual(self.client.post("/code",json=dict(**fields,code=self.code)).status_code,410)
        server.rates.clear()
        fields["ticket"]=self.ticket(10,n)
        with self.db:self.db.execute("UPDATE codes SET expires=0")
        self.assertEqual(self.client.post("/code",json=dict(**fields,code=self.code)).status_code,410)

    @patch.dict(os.environ,BOT_TOKEN="test-only",DWEL_ADMIN_ID="10")
    def test_restricted_numbers(self):
        for action in ("+888","short:777","dev","short:888"):
            bot.screen(self.db,11,action)
        self.assertFalse(self.db.execute("SELECT id FROM accounts").fetchone())
        self.assertNotIn("+888",str(bot.screen(self.db,11,"numbers")))
        self.assertIn("+888",str(bot.screen(self.db,10,"numbers")))
        bot.handle(self.db,{"message":dict(text="/short 1234",chat=dict(id=10,type="private"))})
        self.assertEqual(self.telegram.call_args.kwargs["reply_markup"]["inline_keyboard"][0][0]["copy_text"]["text"],"+8881234")
        self.assertFalse(server.is_admin(self.db,"+8881234"))
        self.verified(10,"+8881234")
        with self.db:self.db.execute("INSERT INTO accounts VALUES(?,?,?)",("+88812345678",11,"+888"))
        self.verified(11,"+88812345678")
        self.assertFalse(server.is_admin(self.db,"+88812345678"))

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_moderation(self):
        a,b=self.auth(10),self.auth(11)
        target=self.number(11)
        def warn(h,k,subject=""):
            return self.client.post("/admin/warning",headers=h,json=dict(target=target,kind=k,subject=subject)).status_code
        self.assertEqual(warn(b,"SCAM"),403)
        self.assertEqual(warn(a,"FAKE"),422)
        self.assertEqual(warn(a,"FAKE","службу поддержки"),200)
        self.assertEqual(self.client.post("/messages",headers=b,json=dict(number=self.number(10),body="Привет")).status_code,200)
        self.assertEqual(self.client.get("/dialogs",headers=a).json()[0]["warning"],"FAKE")
        self.assertIn("службу поддержки",self.client.get("/profile",headers=b).json()["warningText"])
        self.assertEqual(warn(a,"SCAM"),200)
        self.assertEqual(self.client.get("/profile",headers=b).json()["warning"],"SCAM")
        self.assertEqual(warn(a,""),200)
        self.assertNotIn("warning",self.client.get("/profile",headers=b).json())
        self.assertEqual(self.client.post("/admin/username",headers=a,json=dict(target=target,handle="X")).status_code,200)
        self.assertTrue(self.client.get("/profile",headers=b).json()["uniqueHandle"])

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
        with patch.dict(os.environ, DWEL_ADMIN_ID="12345", DWEL_ADMIN_PREFIX="+7"):
            mine = self.client.get("/profile",headers=admin).json()
            gift = dict(verified=False,gifts=[],uid=mine["uid"],serial=mine["serial"],animation=mine["animation"])
            self.assertTrue(gift["serial"])
            self.assertEqual(mine,
                             dict(**gift,gramCents=1000,ordinary=[],stars=0,number=n,title="Разработчик DwelGram",canAdmin=True))
            public = self.client.get("/profile",headers=other,params={"number":n})
            self.assertEqual(public.json(),dict(**gift,number=n,title="Разработчик DwelGram",canAdmin=False))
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

    def test_collection(self):
        def read(owner):
            return self.client.get("/profile",headers=self.auth(owner)).json()
        first = read(101)
        other = read(102)
        self.assertNotEqual(first["serial"],other["serial"])
        server.rates.clear()
        self.assertEqual(first,read(101))

    def test_numeric(self):
        with patch("bot.secrets.randbelow",return_value=78394939):
            self.assertEqual(self.number(111,"+7"),"+788394939")

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_awards(self):
        admin,other=self.auth(10),self.auth(11)
        def me(h):
            return self.client.get("/profile",headers=h).json()
        self.assertEqual(me(other)["stars"],0)
        data=dict(number=self.number(11),stars=20,gift="Роза")
        self.assertEqual(self.client.post("/admin/award",headers=other,json=data).status_code,403)
        self.assertEqual(self.client.post("/admin/award",headers=admin,json=data).status_code,200)
        self.assertEqual(me(other)["stars"],20)
        self.assertEqual(me(other)["gifts"],[dict(name="Роза",count=1)])
        self.assertNotIn("stars",self.client.get("/profile",headers=admin,params={"number":data["number"]}).json())
        data["number"]=self.number(10)
        self.assertEqual(self.client.post("/admin/award",headers=admin,json=data).status_code,200)
        self.assertEqual(me(admin)["stars"],20)

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_spaces(self):
        a,b,c=[self.auth(i) for i in [10,11,12]]
        room=dict(name="Чат",members=self.number(11))
        self.assertEqual(self.client.post("/spaces",headers=b,json=room).status_code,403)
        self.assertEqual(self.client.post("/spaces",headers=a,json=room).status_code,200)
        for h,status in [(b,200),(c,403)]:
            self.assertEqual(self.client.post("/messages",headers=h,json=dict(number="#Чат",body="ok")).status_code,status)
        self.assertEqual(self.client.get("/messages",headers=a).json()[-1]["body"],"ok")
        self.assertEqual(self.client.get("/messages",headers=c).json(),[])
        self.client.post("/spaces",headers=a,json=dict(name="bot",reply="ответ"))
        self.client.post("/messages",headers=b,json=dict(number="@bot",body="/start"))
        self.assertEqual(self.client.get("/messages",headers=b).json()[-1]["body"],"ответ")
        self.assertEqual(len(self.client.get("/messages",headers=a).json()),2)

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_channel(self):
        a,b,c=[self.auth(i) for i in [10,11,12]]
        room=dict(name="Новости",members=self.number(11),channel=True)
        self.assertEqual(self.client.post("/spaces",headers=a,json=room).status_code,200)
        for h,status in [(a,200),(b,403),(c,403)]:
            self.assertEqual(self.client.post("/messages",headers=h,json=dict(number="!Новости",body="ok")).status_code,status)
        self.assertEqual(self.client.get("/dialogs",headers=c).json(),[])
        m=self.client.get("/dialogs",headers=b).json()[0]
        self.assertEqual(m["body"],"ok")
        for h,status in [(b,404),(a,200)]:
            self.assertEqual(self.client.post("/change",headers=h,json=dict(id=m["id"],body="edit")).status_code,status)
        self.assertEqual(self.client.get("/messages",headers=b,params={"before":m["id"]}).json()[0]["body"],"Канал создан")
        self.assertEqual(self.client.post("/change",headers=a,json=dict(id=m["id"])).status_code,200)
        self.assertEqual(self.client.post("/logout",headers=a).status_code,200)
        self.assertEqual(self.client.get("/dialogs",headers=a).status_code,401)

    def test_attachment_privacy(self):
        import base64
        a,b,c=[self.auth(i) for i in [51,52,53]]
        photo=base64.b64encode(b"\xff\xd8\xfftest\xff\xd9").decode()
        msg=dict(number=self.number(52),photo=photo)
        self.assertEqual(self.client.post("/messages",headers=a,json=msg).status_code,200)
        m=self.client.get("/messages",headers=b).json()[0]
        self.assertEqual(m["photo"],1)
        path="/photos/"+str(m["id"])
        self.assertEqual(self.client.get(path,headers=c).status_code,404)
        self.assertEqual(self.client.get(path,headers=b).content,base64.b64decode(photo))
        self.client.post("/change",headers=a,json={"id":m["id"]})
        self.assertEqual(self.client.get(path,headers=b).status_code,404)

    @patch.dict(os.environ,DWEL_NATIVE_ONLY="1")
    def test_native(self):
        data=dict(prefix="+7",password="test-only-secret-1234")
        data.update(self.client.post("/bot/number",json={"prefix":"+7"}).json(),name="Имя")
        account=self.client.post("/register",json=data).json()
        n=account["number"]
        self.assertRegex(n,r"^\+7[0-9]{8}$")
        auth={"Authorization":"Bearer "+account["token"]}
        self.assertEqual(self.client.get("/profile",headers=auth).json()["stars"],0)
        self.assertEqual(self.client.post("/approve",json={"number":n}).status_code,404)
        self.assertEqual(self.client.post("/signin",json=dict(number=n,password="wrong-passphrase")).status_code,401)
        self.assertEqual(self.client.post("/signin",json=dict(number=n,password=data["password"])).status_code,200)
        self.assertFalse(self.client.get("/profile",headers=auth).json()["canAdmin"])
        with patch.dict(os.environ,DWEL_ADMIN_NUMBER=n):
            self.assertTrue(self.client.get("/profile",headers=auth).json()["canAdmin"])
        self.telegram.assert_not_called()

    def test_unified_registration(self):
        self.assertEqual(self.client.post("/bot/number",json={"prefix":"+888"}).status_code,403)
        for prefix in ("+7","+380"):
            reserved = self.client.post("/bot/number",json={"prefix":prefix}).json()
            phone = {"number":reserved["number"]}
            self.assertEqual(self.client.post("/lookup",json=phone).json(),{"exists":False})
            data = dict(reserved,prefix=prefix,name=" Анна ",password="test-only-secret-1234")
            result = self.client.post("/register",json=data).json()
            self.assertEqual(result["number"],phone["number"])
            auth={"Authorization":"Bearer "+result["token"]}
            profile = self.client.get("/profile",headers=auth).json()
            self.assertEqual((profile["name"],profile["stars"]),("Анна",0))
            self.assertEqual(self.client.post("/lookup",json=phone).json(),{"exists":True})
            self.assertEqual(self.client.post("/signin",json=dict(phone,password=data["password"])).status_code,200)
        self.assertEqual(self.client.post("/register",json=data).status_code,403)
        self.telegram.assert_not_called()

    def test_invalid_profile(self):
        data = dict(proof="a"*43,number="+712345678",prefix="+7",name="Анна",password="test-only-secret-1234")
        for change in (dict(prefix="+380"),dict(name=" "),dict(avatar="bad")):
            self.assertEqual(self.client.post("/register",json=data|change).status_code,422)

    def test_only_bot_can_issue(self):
        choice = self.client.post("/bot/number",json={"prefix":"+7"}).json()
        data = dict(choice,prefix="+7",name="Имя",password="test-only-secret-1234")
        self.assertEqual(self.client.post("/register",json=data|{"proof":"x"*43}).status_code,403)
        with self.db:
            self.db.execute("UPDATE reservations SET expires=0")
        self.assertEqual(self.client.post("/register",json=data).status_code,403)
        self.assertEqual(self.client.post("/lookup",json={"number":choice["number"]}).json(),{"exists":False})

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_edit_upgrade(self):
        a,b=self.auth(10),self.auth(11)
        body=dict(name="Анна",handle="anna",birthday="2000-01-01",bio="Привет")
        self.assertEqual(self.client.post("/profile/edit",json=body,headers=a).status_code,200)
        self.assertEqual(self.client.post("/profile/edit",json=body,headers=b).status_code,409)
        self.assertNotIn("birthday", self.client.get("/profile",params={"number":self.number(10)},headers=b).json())
        self.client.post("/admin/award",headers=a,json=dict(number=self.number(11),gift="Роза"))
        for who,status in [(a,409),(b,200),(b,409)]:
            self.assertEqual(self.client.post("/gifts/upgrade",headers=who,json=dict(gift="Роза")).status_code,status)
        profile=self.client.get("/profile",headers=b).json()
        self.assertEqual(profile["gifts"],[])
        self.assertEqual(profile["collection"][0]["name"],"Роза")

    def test_quote_privacy(self):
        a,b,c=self.auth(10),self.auth(11),self.auth(12)
        def send(h,n,**kw):
            return self.client.post("/messages",headers=h,json=dict(number=self.number(n),body="hello",**kw))
        send(a,11)
        mid=self.client.get("/messages",headers=b).json()[0]["id"]
        self.assertEqual(send(c,11,replyTo=mid).status_code,422)
        self.assertEqual(send(b,12,replyTo=mid).status_code,422)
        self.assertEqual(send(b,10,replyTo=mid).status_code,200)
        self.assertEqual(self.client.get("/messages",headers=a).json()[-1]["excerpt"],"hello")

    def test_voice_access(self):
        import base64
        a,b,c=self.auth(10),self.auth(11),self.auth(12)
        raw=b"0000ftypM4A "+b"0"*30+b"mdat"
        def send(value):
            return self.client.post("/messages",headers=a,json=dict(number=self.number(11),voice=base64.b64encode(value).decode()))
        self.assertEqual(send(b"bad").status_code,422)
        self.assertEqual(send(raw).status_code,200)
        msg=self.client.get("/messages",headers=b).json()[0]
        self.assertEqual(msg["voice"],1)
        path="/voices/"+str(msg["id"])
        self.assertEqual(self.client.get(path,headers=c).status_code,404)
        self.assertEqual(self.client.get(path,headers=b).content,raw)
        self.client.post("/change",headers=a,json={"id":msg["id"]})
        self.assertEqual(self.client.get(path,headers=b).status_code,404)

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_gift_transfer(self):
        a,b=self.auth(10),self.auth(11)
        def profile(h):return self.client.get("/profile",headers=h).json()
        self.client.post("/admin/award",headers=a,json=dict(number=self.number(10),stars=20,gift="Роза"))
        gift=dict(number=self.number(11),gift="Роза")
        self.assertEqual(self.client.post("/gifts/send",headers=a,json=gift).status_code,200)
        self.assertEqual(self.client.post("/gifts/send",headers=a,json=gift).status_code,409)
        self.assertEqual((profile(a)["stars"],profile(b)["stars"]),(20,0))
        serial=self.client.post("/gifts/upgrade",headers=b,json=dict(gift="Роза")).json()["serial"]
        self.assertEqual(self.client.post("/gifts/send",headers=b,json=dict(number=self.number(10),serial=serial)).status_code,200)
        self.assertEqual(profile(a)["collection"][0]["serial"],serial)
        self.assertEqual(profile(b)["stars"],0)

    def test_api_bot(self):
        a,b=self.auth(10),self.auth(11)
        info=dict(name="Echo",username="EchoBot")
        def create(h):
            return self.client.post("/botfather/create",json=info,headers=h)
        token=create(a).json()["token"]
        key={"Authorization":"Bearer "+token}
        self.assertEqual(create(b).status_code,409)
        self.assertEqual(self.client.get("/bot/v1/getMe",headers=key).json()["result"]["username"],"echobot")
        self.assertEqual(self.client.get("/botfather/list",headers=b).json(),[])
        self.assertEqual(self.client.get("/profile",headers=key).status_code,401)
        reply=dict(chat_id=self.number(11),text="Hi")
        self.assertEqual(self.client.post("/bot/v1/sendMessage",headers=key,json=reply).status_code,403)
        self.client.post("/messages",headers=b,json=dict(number="@echobot",body="/start"))
        events=self.client.get("/bot/v1/getUpdates",headers=key).json()["result"]
        self.assertEqual(events[0]["message"]["text"],"/start")
        self.assertEqual(self.client.post("/bot/v1/sendMessage",headers=key,json=reply).status_code,200)
        self.assertEqual(self.client.get("/dialogs",headers=b).json()[0]["body"],"Hi")
        self.assertEqual(self.client.post("/botfather/rotate",headers=b,json=info).status_code,403)
        self.assertEqual(self.client.post("/botfather/rotate",headers=a,json=info).status_code,200)
        self.assertEqual(self.client.get("/bot/v1/getMe",headers=key).status_code,401)

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_badges_and_handles(self):
        a,b=self.auth(10),self.auth(11)
        self.client.post("/spaces",headers=a,json=dict(name="News",channel=True,members=self.number(11)))
        def post(path,h,**params):return self.client.post(path,json=params,headers=h)
        for h,code in [(b,403),(a,200)]:
            self.assertEqual(post("/admin/verify",h,channel="!News",enabled=True).status_code,code)
            self.assertEqual(post("/admin/username",h,target="!News",handle="vip").status_code,code)
        self.assertTrue(self.client.get("/dialogs",headers=b).json()[0]["verified"])
        self.assertEqual(post("/resolve",b,handle="@VIP").json()["address"],"!News")
        self.assertEqual(post("/admin/username",a,target=self.number(11),handle="vip").status_code,409)
        self.assertEqual(post("/admin/username",a,target=self.number(11),handle="one").status_code,200)
        self.assertEqual(post("/profile/edit",b,name="Neo",handle="one").status_code,200)
        self.assertEqual(post("/profile/edit",b,name="Neo",handle="newname").status_code,403)
        self.assertEqual(post("/admin/verify",a,channel="!News",enabled=False).status_code,200)
        self.assertFalse(self.client.get("/dialogs",headers=b).json()[0]["verified"])

    def test_birthday_and_privacy(self):
        a,b=self.auth(10),self.auth(11)
        def change(day,**kwargs):
            return self.client.post("/profile/edit",headers=a,json=dict(name="Анна",birthday=day,bio="тест",**kwargs))
        def public():
            return self.client.get("/profile",headers=b,params={"number":self.number(10)}).json()
        for bad in ["1900-02-29","--02-30","--04-31","2100-01-01","1899-12-31","20240101","--00-10"]:
            self.assertEqual(change(bad).status_code,422)
        for day in ("2000-02-29","--02-29","--12-31",""):
            self.assertEqual(change(day).status_code,200)
            self.assertEqual(self.client.get("/profile",headers=a).json()["birthday"],day)
            self.assertNotIn("birthday",public())
        self.assertEqual(change("--02-29",birthdayVisibility="all",bioVisibility="nobody",onlineVisibility="all").status_code,200)
        self.client.get("/dialogs",headers=a)
        self.assertIn("lastSeen",public())
        self.assertEqual(public()["birthday"],"--02-29")
        self.assertNotIn("bio",public())
        change("")
        self.assertNotIn("lastSeen",public())

    def test_call_visibility(self):
        a,b,c=self.auth(10),self.auth(11),self.auth(12)
        self.client.post("/messages",headers=a,json={"number":self.number(11),"body":"https://meet.jit.si/DwelGram-00000000-0000-0000-0000-000000000001"})
        def history(h):return self.client.get("/calls",headers=h).json()
        self.assertEqual(history(c),[])
        item=history(b)[0]
        self.assertIsNone(item["joined"])
        for h,status in [(a,404),(c,404),(b,200)]:
            self.assertEqual(self.client.post("/calls/join",headers=h,json={"id":item["id"]}).status_code,status)
        self.assertTrue(history(a)[0]["joined"])

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_listing(self):
        a,b=self.auth(10),self.auth(11)
        def post(path,h,**values):return self.client.post("/"+path,headers=h,json=values)
        def offers():return self.client.get("/market",headers=b).json()
        self.assertEqual(offers(),[])
        post("admin/award",a,number=self.number(10),gift="Роза",stars=15)
        serial=post("gifts/upgrade",a,gift="Роза").json()["serial"]
        self.assertEqual(post("market/list",b,serial=serial,price=10).status_code,403)
        post("market/list",a,serial=serial,price=10)
        ref=offers()[0]["ref"]
        self.assertEqual(post("market/buy",b,ref=ref).status_code,402)
        post("admin/award",a,number=self.number(11),stars=12)
        post("market/list",a,serial=serial,price=11)
        self.assertEqual(post("market/buy",b,ref=ref).status_code,409)
        ref=offers()[0]["ref"]
        self.assertEqual(post("market/buy",b,ref=ref).status_code,200)
        self.assertEqual(post("market/buy",b,ref=ref).status_code,409)
        self.assertEqual(offers(),[])
        self.assertEqual([self.client.get("/profile",headers=h).json()["stars"] for h in (a,b)],[26,1])
        self.assertEqual(post("profile/status",a,emoji="🔥").status_code,200)
        self.assertEqual(self.client.get("/profile",headers=a).json()["emoji"],"🔥")
        self.assertEqual(post("devices/end",a).status_code,200)
        self.assertTrue(self.client.get("/devices",headers=a).json()[0]["current"])

    def test_dwel_id_and_miniapp(self):
        a,b=self.auth(10),self.auth(11)
        uid=self.client.get("/profile",headers=b).json()["uid"]
        self.assertNotEqual(uid,self.client.get("/profile",headers=a).json()["uid"])
        def post(path,h,**values):return self.client.post("/"+path,headers=h,json=values)
        name="mytestbot"
        key={"Authorization":"Bearer "+post("botfather/create",a,username=name,name="Test").json()["token"]}
        params=dict(username=name,url="https://dwelgram-mobile-api.onrender.com/mini",welcome="Привет")
        self.assertEqual(post("botfather/settings",b,**params).status_code,403)
        self.assertEqual(post("botfather/settings",a,**dict(params,url="javascript:alert(1)")).status_code,422)
        self.assertEqual(post("botfather/settings",a,**params).status_code,200)
        self.assertEqual(post("bots/app",b,username=name).json()["url"],"")
        post("messages",b,number="@"+name,body="/start")
        self.assertEqual(self.client.get("/messages",headers=b).json()[-1]["body"],"Привет")
        self.assertEqual(self.client.get("/bot/v1/getUpdates",headers=key).json()["result"][0]["message"]["from"]["id"],uid)
        self.assertEqual(post("bot/v1/sendMessage",key,chat_id=uid,text="Ответ").status_code,200)
        self.assertEqual(post("bots/app",b,username=name).json()["url"],params["url"])
        post("messages",b,number="@"+name,body="не команда")
        self.assertEqual(self.client.get("/messages",headers=b).json()[-1]["body"],"не команда")

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_shop_offer_and_links(self):
        a,b,c=self.auth(10),self.auth(11),self.auth(12)
        def post(path,h,**values):return self.client.post("/"+path,headers=h,json=values)
        def get(path,h):return self.client.get("/"+path,headers=h).json()
        order=dict(receipt="0"*36,gift="Сердце",number=self.number(11))
        self.assertEqual(post("gifts/buy",a,**order).status_code,402)
        post("admin/award",a,number=self.number(10),stars=50)
        item=post("gifts/buy",a,**order).json()
        self.assertEqual(item,post("gifts/buy",a,**order).json())
        self.assertEqual(get("profile",a)["stars"],35)
        self.assertIn(item["code"],get("messages",b)[-1]["body"])
        self.assertEqual(self.client.get("/g/"+item["code"]).status_code,200)
        self.assertIn("dwelgram://gift/",self.client.get("/g/"+item["code"]).text)
        serial=post("gifts/upgrade",b,gift="Сердце").json()["serial"]
        self.assertEqual(serial,item["serial"])
        post("market/list",b,serial=serial,price=30)
        ref=get("market",a)[0]["ref"]
        self.assertEqual(post("market/offer",a,ref=ref,amount=21).status_code,200)
        offer=get("market/offers",b)[0]
        self.assertEqual(get("market/offers",c),[])
        for user,expected in [(a,403),(c,404),(b,200),(b,404)]:
            self.assertEqual(post("market/decide",user,accept=True,ticket=offer["ticket"]).status_code,expected)
        self.assertEqual(get("profile",a)["stars"],14)
        self.assertEqual(get("profile",b)["stars"],21)
        self.assertTrue(post("gifts/info",a,ref=item["code"]).json()["mine"])
        self.assertEqual(get("market/offers",a),[])
        self.assertIn("#"+str(serial),get("messages",a)[-1]["body"])

    def test_start_payload_and_mini_example(self):
        a,b=self.auth(10),self.auth(11)
        def post(path,h,**values):return self.client.post("/"+path,headers=h,json=values)
        name="minitestbot"
        key={"Authorization":"Bearer "+post("botfather/create",a,username=name,name="Test").json()["token"]}
        url="https://dwelgram-mobile-api.onrender.com/mini"
        self.assertEqual(post("botfather/settings",a,username=name,url=url,welcome="").status_code,200)
        for text in ["/starttest","/START wrong","не /start"]:
            post("messages",b,number="@"+name,body=text)
            self.assertEqual(post("bots/app",b,username=name).json()["url"],"")
        post("messages",b,number="@"+name,body="  /start\n gift123  ")
        self.assertEqual(post("bots/app",b,username=name).json()["url"],url)
        self.assertIn(str(self.client.get("/profile",headers=b).json()["uid"]),self.client.get("/messages",headers=b).json()[-1]["body"])
        self.assertIn('window.DwelGram.WebApp.sendData',self.client.get("/mini").text)
        text="Мини-приложение · 🎂 На день рождения"
        post("messages",b,number="@"+name,body=text)
        events=self.client.get("/bot/v1/getUpdates",headers=key).json()["result"]
        self.assertEqual([x["message"]["text"] for x in events][-2:],["/start gift123",text])

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_upgrade_exact_serial(self):
        a,b=self.auth(10),self.auth(11)
        def post(path,h,**values):return self.client.post("/"+path,headers=h,json=values)
        post("admin/award",a,number=self.number(10),stars=100)
        one,two=[post("gifts/buy",a,number=self.number(11),gift="Мишка",receipt=d*36).json() for d in "12"]
        for owner,result in [(a,409),(b,200),(b,409)]:
            self.assertEqual(post("gifts/upgrade",owner,gift="Мишка",serial=two["serial"]).status_code,result)
        self.assertEqual(post("gifts/info",b,ref=one["code"]).json()["variant"],"Обычный")
        self.assertNotEqual(post("gifts/info",b,ref=two["code"]).json()["variant"],"Обычный")

    @patch.dict(os.environ,DWEL_ADMIN_ID="10",DWEL_ADMIN_PREFIX="+7")
    def test_delivery_is_not_a_pasted_link(self):
        a,b=self.auth(10),self.auth(11)
        def post(path,h,**values):return self.client.post("/"+path,headers=h,json=values)
        self.assertGreaterEqual(len(server.CATALOG["gifts"]),136)
        post("admin/award",a,number=self.number(10),gift="Ginger Cookie")
        serial=post("gifts/upgrade",a,gift="Ginger Cookie").json()["serial"]
        self.assertEqual(post("gifts/send",a,number=self.number(11),serial=serial).status_code,200)
        item=self.client.get("/messages",headers=b).json()[-1]
        self.assertEqual(item["delivery"],"transfer")
        self.assertEqual(post("change",a,id=item["id"],body="edit").status_code,404)
        post("messages",a,number=self.number(11),body=item["body"])
        self.assertIsNone(self.client.get("/messages",headers=b).json()[-1]["delivery"])
        info=post("gifts/info",b,ref=item["body"].split("/")[-1]).json()
        self.assertTrue(info["mine"])
        self.assertIn(info["variant"],server.CATALOG["colors"])

    @patch.dict(os.environ,BOT_TOKEN="test-only",DWEL_ADMIN_ID="10",DWEL_NATIVE_ONLY="1")
    def test_owner_access(self):
        def event(owner,action):
            msg=dict(chat=dict(id=owner,type="private"),message_id=1,text=action)
            if action=="dev":
                update={"callback_query":{"data":action,"id":"x","from":{"id":owner},"message":msg}}
            else:update={"message":msg}
            return self.client.post("/telegram/update",json=update,headers={"X-Telegram-Bot-Api-Secret-Token":server.webhook_secret()})
        self.assertEqual(self.client.post("/telegram/update",json={}).status_code,403)
        event(11,"dev")
        self.assertFalse(self.db.execute("SELECT id FROM accounts WHERE prefix='dev'").fetchone())
        for _ in range(2):
            event(10,"dev")
        n="+888888"
        token=self.client.post("/login",json=self.verified(10,n)).json()["token"]
        h={"Authorization":"Bearer "+token}
        profile=self.client.get("/profile",headers=h).json()
        self.assertTrue(profile["canAdmin"])
        self.assertEqual(profile["stars"],99999999)
        other=self.number(11)
        self.assertEqual(self.client.post("/stars/send",headers=h,json=dict(number=other,amount=10)).status_code,200)
        self.assertEqual(self.client.get("/stars/history",headers=h).json()[0]["amount"],-10)
        self.assertEqual(self.client.post("/admin/verify",headers=h,json=dict(channel=other,enabled=True)).status_code,200)
