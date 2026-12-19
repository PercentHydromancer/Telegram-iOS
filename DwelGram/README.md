# DwelGram

Отдельная цель iOS 16+ в исходном дереве PercentHydromancer/Telegram-iOS (4334a025cfdfcbf10ed5d98d5f07914797e7c19f). Сборка //Telegram:DwelGram использует main.m, Application.swift, LaunchScreen и библиотеки Telegram iOS. Профиль берёт градиенты AvatarPlaceholderColors, время адаптировано из ChatListTimestamp.swift в WatchApp. Свой делегат запускает экраны в Telegram/Telegram-iOS/DwelGram. Обычная цель Telegram сохранена. Штатные экраны чатов и профилей Telegram зависят от TelegramEngine и ещё не перенесены на собственный API. Звонки, каналы, медиа, уведомления и платежи не реализованы.

## Тестовый запуск на Mac

Из корня архива перейди в DwelGram. Используй Python 3.12. Создай бота в @BotFather командой /newbot. В первом терминале zsh выполни команды и вставь токен в скрытый запрос.

```sh
cd DwelGram
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m unittest -v
read -rs 'BOT_TOKEN?Токен бота: '
export BOT_TOKEN
python bot.py
```

В личном чате с ботом отправь /id. Для единственного профиля администратора укажи полученный числовой ID и один префикс (+7, +380 или +888). В остальных профилях метка скрыта. По умолчанию без ID права не выдаются. Для смены владельца перезапусти API с новыми настройками. Храни их на сервере.

Во втором терминале из корня архива запусти API с тем же токеном и рабочим каталогом.

```sh
cd DwelGram
source .venv/bin/activate
read -rs 'BOT_TOKEN?Токен бота: '
read 'DWEL_ADMIN_ID?Telegram ID владельца: '
read 'DWEL_ADMIN_PREFIX?Префикс профиля (+7 по умолчанию): '
export BOT_TOKEN DWEL_ADMIN_ID
export DWEL_ADMIN_PREFIX=${DWEL_ADMIN_PREFIX:-+7}
python -m uvicorn server:app --host 127.0.0.1 --port 8765 --workers 1
```

## Сборка симулятора

Используй версии из versions.json и настрой конфигурацию сборки по корневому README.md. Скопируй build-system/template_minimal_development_configuration.json в локальный файл вне репозитория и заполни параметры сборки. В корне проекта на Mac с Apple Silicon запусти (путь к конфигурации замени своим):

```sh
python3 build-system/Make/Make.py --cacheDir="$PWD/.build-cache" build \
  --configurationPath=/path/to/configuration.json --xcodeManagedCodesigning \
  --configuration=debug_sim_arm64 --buildNumber=1 --target=//Telegram:DwelGram
```

Сборка iOS на Linux не проверялась. Для устройства понадобятся подпись и профиль для bundle ID с суффиксом .dwelgram и доступный по HTTPS адрес base в Telegram/Telegram-iOS/DwelGram/DwelGram.swift. 127.0.0.1 подходит для симулятора на том же Mac, что и API.

## Проверка

1. В боте выбери /start → Номера → префикс владельца. Скопируй номер целиком, например +7-DG-12345678, в DwelGram и запроси код. Введи 6 цифр из бота. Код действует пять минут, допускается пять попыток.
2. Открой «Мой профиль». У владельца под номером должна быть метка «Разработчик» и ниже статистика аккаунтов и сообщений.
3. Открой второй аккаунт, введи номер владельца в поле собеседника и нажми «Профиль собеседника». Видна метка, статистика скрыта. При смене профиля нет остаточных данных. Проверь обе темы, перенос длинных номеров и закрытие карточки.
4. Отправь сообщение, на принимающей стороне нажми «Обновить сообщения» и выбери диалог.

## Ограничения

Используй тестовые данные. Внутренние номера работают только в DwelGram. Бот привязывает их к Telegram ID, включая +888. Собеседникам этот ID не передаётся. Telegram нужен для доставки кодов. Сервер хранит сообщения в SQLite открытым текстом. Коды хранятся в памяти одного процесса. Сессия действует сутки, выход очищает данные приложения локально. Загружаются последние 100 сообщений по всем диалогам вместе. Перед публичным запуском нужны защита хранилища, управление сессиями, защита от спама и настройка HTTPS.

В архив включены исходники 14 подмодулей. Десять бинарных моделей распознавания речи tinyasr для тестов не входят в сборку приложения и в архив. Для этих тестов в Git-копии с загруженным подмодулем выполни `git -C third-party/tinyasr/tinyasr sparse-checkout disable`. Для ZIP можно получить каталог models из https://github.com/dkaraush/tinyasr/tree/58acbfdfd73e31523f4d9ec80b9aae3c0e582f49 и положить в third-party/tinyasr/tinyasr/.
