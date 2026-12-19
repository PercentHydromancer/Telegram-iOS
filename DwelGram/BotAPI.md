# DwelGram Bot API v1

Откройте личный диалог **BotFather** в DwelGram. Нажмите **/newbot**, введите имя и уникальный адрес из 5–32 латинских букв, цифр и подчёркиваний. Адрес должен начинаться с буквы и заканчиваться на `bot`. Скопируйте токен в защищённое хранилище. При утечке нажмите **Перевыпустить**. Старый токен сразу перестанет работать.

Базовый адрес — `https://dwelgram-mobile-api.onrender.com/bot/v1`. Тестовое хранилище временное. После перезапуска могут исчезнуть аккаунты, боты и сообщения. Не используйте его для личных данных.

Все запросы используют заголовок `Authorization: Bearer <DWEL_BOT_TOKEN>`. Для POST добавьте `Content-Type: application/json`. Не указывайте токен в ссылке и не публикуйте его. Адреса и токены работают только в DwelGram.

| Метод | Параметры | Ответ в поле result |
|---|---|---|
| GET /getMe | Нет | username, first_name, is_bot |
| GET /getUpdates | offset от 0, limit от 1 до 100, по умолчанию 50 | Массив входящих сообщений по возрастанию update_id |
| POST /sendMessage | chat_id — строка с внутренним номером, text — от 1 до 4000 символов | Отправленное сообщение |

Пример входящего сообщения

```json
{"ok":true,"result":[{"update_id":42,"message":{"message_id":42,"date":1700000000,"chat":{"id":"+88812345678","type":"private"},"text":"/start"}}]}
```

Бот может отвечать только пользователям, которые уже написали ему. Для следующего запроса передайте последний обработанный update_id плюс один. Удалённые сообщения исчезают из выдачи. Число date означает секунды с 1 января 1970 года UTC. Для вложений без подписи поле text пустое. В этой версии бот получает только текст и метаданные.

## Проверка на Python 3

Задайте переменную окружения DWEL_BOT_TOKEN и отправьте боту /start из DwelGram. Пример читает одну страницу и выводит текст. Для ответа вызовите send с нужным chat_id.

```python
import json
import os
from urllib.request import Request, urlopen

base = "https://dwelgram-mobile-api.onrender.com/bot/v1/"
headers = {"Authorization": "Bearer " + os.environ["DWEL_BOT_TOKEN"],
           "Content-Type": "application/json"}

def api(method, body=None):
    data = json.dumps(body).encode() if body is not None else None
    with urlopen(Request(base + method, data=data, headers=headers), timeout=120) as r:
        return json.load(r)["result"]

def send(chat_id, text):
    return api("sendMessage", {"chat_id": chat_id, "text": text})

print(api("getMe"))
for event in api("getUpdates?offset=0&limit=50"):
    message = event["message"]
    print(event["update_id"], message["chat"]["id"], message["text"])
```

Ошибки возвращают HTTP 401 при недействительном токене, 403 при отсутствии права писать в чат, 422 при неверных полях и 429 при превышении лимита. После 429 подождите перед повторной попыткой. Для sendMessage действует лимит 60 запросов за 10 минут на пару IP и бот. Также действует общий лимит сервиса.

## ID, команда /start и мини-приложения

В профиле у каждого аккаунта есть числовой ID DwelGram. Он сохраняется в базе при повторном входе. Временная база Render может быть сброшена при перезапуске. В ответе getUpdates поле `message.from.id` содержит этот ID. В sendMessage можно передать его числом в `chat_id`. Прежний формат внутреннего номера тоже поддерживается. Бот может ответить только после сообщения пользователя.

В разделе BotFather откройте настройки своего бота. Укажите приветствие и, при необходимости, HTTPS-ссылку на мини-приложение. Встроенное приветствие отправляется при команде `/start` и при `/start аргумент`. Команда остаётся в getUpdates, поэтому во внешнем обработчике можно пропустить повторное приветствие.

После команды кнопка открывает страницу в изолированном окне Safari внутри приложения с подтверждением адреса. DwelGram не добавляет в URL токены, номер или ID. Не передавайте секреты через URL. Пример для проверки — [мини-приложение выбора подарка](https://dwelgram-mobile-api.onrender.com/mini). В этой версии нет Telegram WebApp JS Bridge и встроенной авторизации пользователя на стороннем сайте.
