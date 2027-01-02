# DEADLY GAMBIT · WORD WAR

Bizarre Anomalies v0.31.0 · [Комната и ставки](POCKET_DIMENSION.md) · [English quick start](#english-quick-start) · [Dictionary credits](#dictionary-credits)

## Как играть

В `!bzr` выдайте аномалию №19. Выберите шестой слот, нажмите ПКМ и выберите **WORD WAR** с флагом RUS. ЛКМ вызывает подсвеченного игрока в пределах 400 юнитов. При первом запуске по умолчанию выбрана рулетка. Выбор сохраняется у инициатора. Знать русский нужно обоим, интерфейс BZR можно оставить английским.

Пока вы приходите в себя за столом, у каждого есть 10 секунд на личную ставку. Если ничего не выбрать, останется DISARM. Кто рискнул больше, ходит первым и получает три карты. При равных ставках начинает инициатор, карт нет. Настоящие тела остаются в обычном мире.

1. На первом ходу табло показывает «?». Введите любое допустимое слово и нажмите Enter. Затем золотистая часть поля содержит одну или две обязательные буквы. При «А» напишите «спирант». Backspace и выделение всего текста меняют только ваше продолжение. При ошибке его можно сразу исправить. При смене хода поле очищается. Имена обоих участников видны над полем, подчёркнуто имя отвечающего. Если осталась английская раскладка, `ghbdtn` превратится в «привет» прямо в поле.
2. После «АВТОМАТ» соперник может написать «ТАНЦЕВАТЬ», а вы можете продолжить словом «ТЕЛЕФОН». Повторять слова любого участника нельзя. Учитываются только принятые ответы. Ошибку увидит только автор. Время продолжит идти.
3. На своём ходу можно нажать карту мышью или удерживать Q четверть секунды и отпустить над выбранной картой. Короткое Q печатает «й». Меню сохраняет черновик и не останавливает часы. Для голосового чата при наборе удерживайте Tab и используйте обычную клавишу микрофона. Отпустите Tab, чтобы продолжить ввод.
4. При нуле на серверном таймере проигрывает тот, чей сейчас ход. Только после возврата применяется его собственная ставка. Досрочное прекращение без результата, гибель настоящего тела или обрыв соединения не создают штраф сами по себе.

| Карта | Запас на всю партию | Действие |
| --- | --- | --- |
| TIME EXTENSION | 2 | Добавляет 12 секунд к остатку. Обе можно потратить в один ход. Остаток сгорает при передаче хода. |
| SKIP | 1 | Возвращает те же буквы сопернику. Он получает полный стандартный таймер. История и сложность сохраняются. |

DOUBLE SHOT остаётся в русской рулетке.

## Слова и второй раунд

Разрешены существительные в именительном падеже единственного числа, инфинитивы, включая возвратные, и полные прилагательные в мужском роде единственного числа именительного падежа. Подходят также распространённые местоимения и наречия, русские личные имена, научные термины, разговорные и ненормативные слова. Например, «Иван», «лёжа», «щекотка», «нелюдь» и «асимптота». У последнего слова одна «с».

Используйте от 2 до 32 русских букв без пробелов и дефисов. Единственное исключение по минимальной длине — «я». Пробелы по краям игнорируются. Регистр не важен. «Ё» и «Е» считаются одной буквой, в том числе при проверке повторов. Существование допустимого значения достаточно для омонима. Например, «пила» подходит как инструмент.

После 20 принятых ответов табло гаснет на 2,6 секунды. Таймер нового хода запускается после перехода. В **ROUND II — DOUBLE LETTER** нужны две соседние буквы в конце слова. Сначала пропускаются конечные Ь, Ъ, Ы, Й. Если предыдущая буква тоже неудобна, сервер не склеивает буквы через неё. Для пары должно остаться хотя бы 15 неиспользованных ответов. Если их меньше, достаточно одной последней допустимой буквы. Если и на неё нет вариантов, сервер берёт другую доступную букву.

Например, «ИГРА» даёт «РА», «РАБОТА» даёт «ТА», а «ТАНЕЦ» даёт «Ц», потому что ответов на «ЕЦ» мало. «ПЛАТЬЕ» даёт «Е», без искусственного «ТЕ».

| Принято слов на двоих | Секунд на следующий ответ |
| --- | ---: |
| 0–3 | 12 |
| 4–7 | 11 |
| 8–11 | 10 |
| 12–15 | 9 |
| 16–19 | 8 |
| 20–29 | 15 |
| 30–39 | 12 |
| 40–49 | 10 |
| 50 и более | 8 |

## Проверка на сервере

Полностью замените одну папку `garrysmod/addons/bizarre_anomalies`, перезапустите сервер и переподключите клиентов. Для запуска игры требуются два живых игрока. Для проверки изоляции нужен третий наблюдатель.

**Даже принудительный запуск применяет настоящие ставки.** В первом прогоне оставьте DISARM. Не проверяйте BANKRUPTCY и DEATH SENTENCE на персонаже, чьи вещи или способности вы хотите сохранить.

```text
status
bz_dimension_debug 1
bz_dimension_force 3 7 wordwar
bz_dimension_status
```

Вместо 3 и 7 укажите UserID из `status`. Для проверки обычного вызова используйте `bz_dimension_give 3`, затем ПКМ и ЛКМ. Команда `bz_dimension_force 3 7` по-прежнему запускает рулетку. Чтобы прекратить партию до проигрыша, введите `bz_dimension_end 3`. В конце проверки отключите журнал через `bz_dimension_debug 0`.

- Проверьте пробуждение с двух мест, свет, ориентацию панели, голос и видимость снаружи. Убедитесь, что на столе нет оружия. Сравните часы на табло и в HUD.
- Начните игру без буквы, попробуйте SKIP на первом ходу и убедитесь, что выбор слова остаётся свободным. Сверьте имена и подсветку хода на обоих клиентах. Проверьте исправление опечатки, вставку целого слова и двойную начальную букву в слове «ввод».
- Поставьте разные ставки. Напечатайте «мой» и проверьте удержание Q в середине слова, клик мышью, возврат фокуса и сохранность текста. Потратьте оба продления за ход. Проверьте неверный ответ и отсутствие текста в чате.
- Дойдите до двадцатого ответа. Проверьте паузу и следующие 15 секунд. Примените SKIP и сверьте те же буквы на обоих экранах. Повторите с высокой задержкой. Важно, когда сервер получил ответ.
- Дождитесь проигрыша. Сверьте исходный организм, инвентарь, наказание, камеру и клавиши. Проверьте разрыв соединения и смерть исходного тела в отдельном прогоне.
- Запустите две комнаты одновременно. `tables` считает только партии с загруженным словарём. Проверьте, что слово, сыгранное в одной партии, разрешено в другой. После закрытия последней комнаты активный индекс больше не удерживается.

## Словарь сервера

| Категория после устранения повторов | Слов |
| --- | ---: |
| Существительные | 34 822 |
| Инфинитивы | 12 010 |
| Прилагательные | 11 112 |
| Местоимения | 40 |
| Наречия | 2 837 |
| Личные имена | 340 |
| Дополнения из игрового тестирования | 27 |
| **Всего** | **61 188** |

Используется фиксированный список, собранный до запуска сервера. Словарь не претендует на полный охват русского языка. Редкое корректное слово может отсутствовать. Омонимы, границы частей речи и устаревшая лексика иногда требуют ручной проверки. Слово с несколькими разрешёнными значениями учитывается в одной категории. В статистике генератора сначала учитываются местоимения, затем существительные, глаголы, прилагательные, наречия и имена. В строке дополнений учтены только новые записи. Все 52 061 слова прежней версии сохранены.

Для поправок отредактируйте `lua/bizarre/locale/wordwar_extra.lua` внутри `return [[ ... ]]` на сервере. Одна строка добавляет начальную форму, строка с минусом перед словом исключает её. Не указывайте оба варианта для одного слова. Когда последняя партия закрыта, следующая загрузка использует обновлённые данные. При замене файлов работающего аддона лучше дождаться конца раунда и перезапустить сервер. Основной файл `wordwar_ru.lua` перезаписывается генератором. В нём данные находятся в многострочном комментарии Lua, который читает только сервер.

Словарь не добавлен в `AddCSLuaFile`. Клиент получает алфавит, правила отображения и события конкретной партии. Ввод передаётся только по Enter. У каждой комнаты есть журнал использованных слов и счётчики расхода префиксов. Сервер вычитает их из общих частот по первой букве и паре. Если столы открылись одновременно, загрузчик обрабатывает один общий блок в 1024 строки за тик. Загрузка начинается после подготовки временных тел. Освобождение последней ссылки позволяет сборщику мусора удалить индекс без принудительного вызова GC.

### Измерения

Основной файл занимает 1 177 736 байт. В семи запусках LuaJIT 2.1 через Lupa на Linux медиана загрузки составила 60,29 мс процессорного времени за 60 порций. Максимальная порция заняла 7,14 мс. Прирост после сборки мусора составил около 5,54 МиБ. В сериях по 100 000 повторов медиана времени приёма слова с нормализацией, обновлением счётчиков, выбором префикса и сбросом примера составила 4,10 мкс. Это измерения Lua без нагрузки движка, сети и отрисовки.

### English quick start

Select slot 6 and right-click **WORD WAR · RUS**. Left-click a highlighted player. Both players need Russian. The first player can open with any valid Russian word, even if the opening turn was passed to them. On later turns type after the locked gold letters and press Enter. Invalid answers leave your draft editable. The underlined name shows whose turn it is. All 61,188 entries are shared across games. The list includes nouns, infinitives, masculine adjectives, pronouns, adverbs, first names, science terms and slang, including profanity. English keyboard positions are mapped locally. Tap Q to type the corresponding Russian letter. Hold Q for a quarter second or click a card to play it. Hold Tab while using your voice key during text entry.

The higher stake gets the opening turn, two 12-second extensions and one skip. On a tie the challenger opens with no bonus. Invalid answers cost time. After 20 accepted words, play two-letter prefixes whenever at least 15 unused answers remain. A skip sends the same prefix back with a fresh clock. Time running out applies your own stake after you return. Admin tests with `bz_dimension_force 3 7 wordwar` apply those consequences too.

### Dictionary credits

The generated Russian word list in `lua/bizarre/locale/wordwar_ru.lua` is an adaptation distributed under [Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/). This notice applies to the word list. Preserve attribution and share adaptations of the list under the same terms.

- [OpenCorpora](https://opencorpora.org/dict.php), contributors to the OpenCorpora Russian morphological dictionary, revision 417150, format 0.92. Data licensed under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). Obtained via [pymorphy3-dicts-ru 2.4.417150.4580142](https://pypi.org/project/pymorphy3-dicts-ru/2.4.417150.4580142/).
- Frequency selection uses [wordfreq 3.1.1](https://pypi.org/project/wordfreq/3.1.1/), Robyn Speer and contributors. Its [data and source acknowledgments](https://github.com/rspeer/wordfreq#license) specify [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). See also [Speer, 2022, wordfreq v3](https://doi.org/10.5281/zenodo.7199437).
- Source acknowledgments from wordfreq include [Wikipedia contributors](https://www.wikipedia.org/), [Google Books Ngram Viewer](https://books.google.com/ngrams), [University of Leeds Centre for Translation Studies](http://corpus.leeds.ac.uk/list.html), [ParaCrawl](https://paracrawl.eu/), [OPUS OpenSubtitles](https://opus.nlpl.eu/OpenSubtitles.php) and [OpenSubtitles](https://www.opensubtitles.org/). Marc Brysbaert and colleagues created the freely available [SUBTLEX data](http://crr.ugent.be/programs-data/subtitle-frequencies) credited by wordfreq.

The offline build filters tagged forms, excludes uncurated proper names and abbreviations by tag, weights headwords and observed forms, folds the two spellings of E, removes duplicates and adds curated short entries, pronouns and given names. Server maintainers can add one word per line in `lua/bizarre/locale/wordwar_extra.lua` or prefix it with a minus sign to exclude it. No raw frequency tables are shipped.

To reproduce the list from the repository root, run `python3 -m pip install pymorphy3==2.0.6 pymorphy3-dicts-ru==2.4.417150.4580142 wordfreq==3.1.1` in a separate build environment, then `python3 tools/build_wordwar.py`. The game server needs none of these tools. The generated file has SHA-256 `e34c90e954ad2b7deafc8138f4fd9faf49aa40a8d8c5337ada08069155cedb08`. The repository test `texlua tests/wordwar.lua` runs from the addon directory.
