# Bizarre Anomalies v0.31.0 · WORD WAR & HITMAN

**EN** · Type `!bzr` in chat. The yellow **?** next to the language flags opens all 21 guides for everyone. In the admin menu, right-click a card to read its guide. Left-click under **Anomalies** to give or remove a power. Blue means the selected player has the weapon. Green marks other active anomalies. **Events** has the server-wide settings.

New players get a welcome screen after they can control their character. Click `!bzr` to copy it. Use **Got it** or Escape to dismiss the screen on this device. Enter `bz_help` in the client console to reopen it anytime.

**RU** · Напишите `!bzr` в чат. Жёлтый **?** справа от флагов открывает весь справочник из 21 статьи для любого игрока. В меню администратора ПКМ по карточке открывает справку. Во вкладке **Аномалии** ЛКМ выдаёт или снимает способность. Синий цвет означает, что у выбранного игрока есть оружие, зелёный отмечает остальные активные аномалии. Настройки для всего сервера остались во вкладке **Ивенты**.

При первом знакомстве приветствие появится, когда вы уже управляете персонажем. Нажмите на `!bzr`, чтобы скопировать команду. Кнопка **Понятно** или Escape закроет окно и сохранит выбор на этом компьютере. Чтобы открыть окно снова, введите `bz_help` в клиентской консоли.

## CHEAP TRICK · Events

**EN** · Open `!bzr` → Events → CHEAP TRICK. One random player hears a whisper. Keep their back in view for 1.5 seconds within 20 m and the curse kills them, then jumps to you. Each carrier has 10 seconds of immunity. The event lasts five minutes.

**RU** · В `!bzr` откройте «Ивенты» → CHEAP TRICK. Случайный игрок услышит шёпот. Если кто-то смотрит ему в спину 1,5 секунды подряд с расстояния до 20 м, носитель погибает. Проклятие переходит к наблюдателю. У каждого носителя есть 10 секунд иммунитета. Ивент длится пять минут.

| Admin console / Команды администратора | EN | RU |
|---|---|---|
| `bz_trick_start` | Start or restart | Запуск или перезапуск |
| `bz_trick_status` | Carrier, timers and observer count | Носитель, таймеры и число наблюдателей |
| `bz_trick_give 7` | Transfer to UserID 7 from `status` | Передать игроку с UserID 7 из `status` |
| `bz_trick_stop` | End early | Досрочно завершить |

**Проверка с тремя игроками.** Назначьте носителя и дождитесь конца иммунитета. Сначала прервите взгляд дверью или поворотом корпуса. Затем пусть два игрока посмотрят на спину с разницей в полсекунды. Проклятие должно перейти только к первому. Проверьте вспышку, потерю сознания, VANISH и возвращение из DEADLY GAMBIT. При обычной смерти или выходе носителя сервер выбирает случайного живого игрока вне комнаты. Если подходящих игроков нет, отсчёт ивента продолжается.

**20 · HITMAN**

Equip HITMAN and click once to vanish for 15 seconds. Clicking again does nothing. The 35-second cooldown starts when you reappear. Slow walk to stay quiet. A kick started while invisible can knock a weapon out of someone's hands if you actually hit them from behind.

Возьмите HITMAN и нажмите ЛКМ. Невидимость длится 15 секунд, повторный клик её не отменяет. Отсчёт 35 секунд до следующей активации начинается при выходе. Для бесшумного шага зажмите Alt. Начните пинок в невидимости и попадите со спины, чтобы выбить оружие.

**DISGUISE** · With HITMAN equipped, right-click another player’s corpse at close range. You take their appearance and Z-City name. Their gear and abilities stay behind. You move, spend stamina and make noise like an ordinary player. Exposure keeps building under the mask, but you feel no pressure until it comes off. Attack a player, kick, take a hostile hit or choose **Remove disguise** in the Z-City Q menu to break cover.

**DISGUISE** · Возьмите HITMAN и вблизи нажмите ПКМ на теле погибшего игрока. Скопируются внешность и имя Z-City. Снаряжение и способности останутся у хозяина. Под маской походка, шум и выносливость обычные, VANISH недоступен. Чужие взгляды продолжают накапливать внимание. Последствия вернутся при разоблачении. Атака на игрока, пинок или вражеский урон снимут маску. Снять её самому можно через Q.

| Rear melee hit / Удар в спину | Result / Результат |
|---|---|
| 0–10% EXPOSURE, including 10%, outside DISGUISE | Double damage / Двойной урон без маски |
| Over 10% or in DISGUISE | Normal damage / Обычный урон при внимании выше 10% или под маской |
| Knife swing started in VANISH or DISGUISE at exactly 0% | One native neck artery wound on a successful rear hit / Попадание ножом со спины повреждает шейную артерию. Важен момент замаха. |

**v0.31.0** · Replace the entire addon, restart the server and reconnect clients. HITMAN sends new private HUD fields. Замените всю папку аддона, перезапустите сервер и переподключите игроков. Для HUD HITMAN нужны одинаковые версии на обеих сторонах.

#### HITMAN · Admin test / Проверка администратором

Use `status` to find the player's UserID. Замените `3` на UserID из `status`. Включите отладку перед пинком. После проверки отключите её командой `bz_hitman_debug 0`.

```text
bz_hitman_debug 1
bz_hitman_give 3
bz_hitman_status 3
```

Test with a corpse and a second client. Check the borrowed name, skin and clothes, then drop the disguise through Q, a kick, incoming damage and an attack in separate trials. Compare a knife, bat and axe at 0%, 10% and 11%. Use `bz_hitman_exposure 3 0` to set the starting value. Exposure continues to change. Server logs show the actual weapon class, source and switches.

Попросите второго игрока проверить имя при наведении, одежду и возвращение внешности. Отдельно проверьте Q, пинок, получение удара, собственную атаку, смерть и `bz_hitman_remove 3`. Возьмите биту после ножа и снова подберите нож. Сравните попадания сзади при 0%, 10% и 11%. Команда `bz_hitman_exposure 3 0` задаёт начальное значение, затем внимание снова меняется. Если вернётся нож с надписью SE, в серверной консоли найдите строки `[HITMAN] equip`, `switch` и `knife grant`.

Use the native Z-City kick (`hg_kick`) during VANISH. Compare a rear hit, a frontal hit and a miss. `bz_hitman_resetcd 3` clears the cooldown for another test. Disable logging with `bz_hitman_debug 0`.

Во время VANISH выполните штатный пинок Z-City (`hg_kick`). Сравните попадание сзади, спереди и промах. Для повтора после выхода из невидимости используйте `bz_hitman_resetcd 3`. Звуки входа и выхода находятся в `sound/bizarre_anomalies/hitman/vanish_in.wav` и `vanish_out.wav`.

**19 · DEADLY GAMBIT · BETA**

**EN** · Equip slot 6. Right-click to choose **Russian Roulette** (default) or **WORD WAR**. Left-click the highlighted player within 400 units. Your real bodies stay outside. Pick a safe spot first.

You have 10 seconds to choose what you’ll lose. The default is DISARM. The higher stake wins first turn and the game’s bonus cards. A tie gives the challenger first turn with no cards.

- **Russian Roulette** · Left-click to shoot across the table. Hold Q to spin once per turn or shoot yourself. A dry click on yourself keeps the turn. A dry click on your opponent passes the gun. DOUBLE SHOT tries the next chamber if the first one clicks.
- **WORD WAR · RUS** · Open with any valid Russian word. The field fills in the required letters on later turns. Type the rest and press Enter. The 61,188 entries include names, adverbs, science terms and slang. No repeats. After 20 accepted words the board switches to two letters whenever at least 15 answers remain. A higher stake gets two 12-second extensions and one skip. Tap Q to type, hold it for cards or click them directly.

**RU** · Выдайте аномалию через `!bzr`. В шестом слоте нажмите ПКМ для выбора игры, затем ЛКМ по подсвеченному игроку в пределах 400 юнитов. Найдите укрытие заранее, ваши тела останутся снаружи.

За 10 секунд решите, чем рискуете сами. По умолчанию стоит DISARM. Кто поставил больше, ходит первым и получает карты выбранной игры. При равных ставках начинает инициатор без бонуса.

- **Русская рулетка** · Выбрана по умолчанию. ЛКМ стреляет в соперника. Зажмите Q, чтобы выстрелить в себя или прокрутить барабан раз за ход. Щелчок в себя сохраняет ход, в соперника передаёт ему оружие. DOUBLE SHOT пробует следующую камору, если первая пуста.
- **WORD WAR · RUS** · Начните с любого допустимого слова. Дальше нужные буквы уже в поле. Допишите слово и нажмите Enter. В словаре 61 188 слов, включая имена, наречия, термины и сленг. После 20 ответов играйте на две буквы, если осталось хотя бы 15 вариантов. Большая ставка даёт два продления по 12 секунд и один пропуск. Короткое Q печатает «Й», удержание открывает карты. На них можно нажимать мышью.

[WORD WAR · Правила, словарь и тестирование / Rules, data credits and tests](bizarre_anomalies/WORD_WAR.md)

| Risk / Ставка | Only the loser pays | Только для проигравшего |
| --- | --- | --- |
| 1 · DISARM | No combat weapons for 30 s. Medicine still works. | 30 с без боевого оружия. Лечение доступно. |
| 2 · CONFUSION | Reversed movement for 60 s. Aim stays normal. | 60 с обратного движения. Камера без изменений. |
| 3 · BLOOD PRICE | Lose 1,500 ml of blood. | Потеря 1500 мл крови. |
| 4 · BANKRUPTCY | Lose ordinary gear, weapons and ammo. | Потеря обычного снаряжения, оружия и патронов. |
| 5 · DEATH SENTENCE | Lose all BZR powers, then die. | Снятие всех аномалий BZR и смерть. |

[Two-player test / Проверка вдвоём](bizarre_anomalies/POCKET_DIMENSION.md) · `bz_dimension_force 3 7` **applies real penalties**. Команда запускает партию с реальными последствиями. Для безопасного прерывания до боевого выстрела используйте `bz_dimension_end 3`. Замените номера на UserID из `status`.

Bizarre Anomalies is a multiplayer addon for **Garry’s Mod with Z-City**. Stop time, fight for control of another player's mind in a series of skill checks, or send a double ahead while you slip away. The powers interact with Z-City’s weapons, injuries and ragdolls. This build includes both forms of SCHULTZ, TIME STOP, PARALLEL PARADOX and the server-wide Door Paradox event.

**[18 — INVERSE](bizarre_anomalies/INVERSE.md)** · Pick one threat to shrug off. Everything else hits harder the farther it sits from your immunity. Start with fists, equip INVERSE and hold primary fire to climb one tier every 3 seconds. Secondary fire takes you down a tier in 1.5 seconds. The green bar fills as you charge. The red bar drains as you step down or lose a tier every 9 seconds. Switch weapons freely. Beware of a punch when you're set to block grenades.

**[18 — INVERSE](bizarre_anomalies/INVERSE.md)** · Выберите аномалию в `!bzr`. Сразу действует защита от кулаков. Возьмите INVERSE и удерживайте ЛКМ для подъёма на один сегмент за 3 с или ПКМ для снижения за 1,5 с. Зелёная полоса показывает зарядку, красная — ручное снижение или спад за 9 с. С другим оружием защита сохраняется. Чем дальше категория атаки от вашей защиты, тем опаснее попадание.

[Weapon table / Классификация оружия](INVERSE_WEAPONS.md) · Z-City, WFA, BZR

**v0.22.1** · Press **J** once when MANDOM is ready. Holding the key won’t queue another rewind. This update also fixes how observers see OFF AXIS, improves DIVER DOWN on glass, fences and upper floors, and keeps both SCHULTZ revolvers in sync with their HUD.

**v0.22.1** · Для MANDOM нажмите **J** один раз после готовности. Удержание не ставит повтор в очередь. Исправлены отображение OFF AXIS у наблюдателей, проверка окон и перекрытий DIVER DOWN и синхронизация барабанов обеих форм SCHULTZ. Обновите сервер и клиенты вместе.

**[DIVER DOWN](bizarre_anomalies/DIVER_DOWN.md)** · Walk into a wall to slip through. Back up or turn around to return. Double-tap **crouch** within 0.3 seconds to sink through one floor. Press **jump** before you emerge to return upstairs. Each crossing takes about four seconds. Watch the drop indicator before stepping out of an upper floor. You can fall all the way to the street and take normal fall damage.

**BLOOD RAGE** · Head hits now go through Z-City’s injury system without an extra 500 ml blood cost. Movement still scales up to ×2.2. The ×6 multiplier applies to punches.

**OFF AXIS** · Press **O** to toggle GRAVITY WALK. Keep moving to run up walls, round corners and cross the ceiling. Look around freely or jump away from the surface. Switch it off at height and you’ll fall. The compass shows your key as soon as you receive the anomaly. Use `bz_axis_key h` to switch to H or `bz_axis_key o` to return to O. Your Source bindings stay intact.

**v0.20.3** · Keep your momentum when jumping off a wall. Hold **Alt** to walk slowly or **Shift + W** to sprint. The compass sits above Z-City chat. This build changes how clients follow turns in tunnels, so update the server and clients together.

**Parallel Paradox** · Aim at your double and press the middle mouse button to open the order wheel. Hover over the mask to choose HOLD, SHY, STANDARD or CURIOUS. A curious double matches a stranger’s pace and shows you their outline, even through walls, while it has a clear view of them. The wheel shows your double’s current orders, health and grenade. STANDARD doubles explore new routes and glance at passers-by for 1–3 seconds. Aim a gun at one and it bolts. SHY doubles weave on the way to cover and remember danger spots for a minute. Everyone nearby can hear the immortal pursuer arrive. You have five seconds to get away before it moves or pulls you in. The immortal pursuer opens unlocked doors. If a lock blocks its only route, listen for three knocks. Only the owner sees and hears the brief tunnel effect during DIMENSIONAL SWAP. Weapon imitation and ENGAGE are temporarily disabled. Give a regular double a frag or flashbang and send it on a HUNT. It releases the grenade instead of kicking. A running double carries the grenade forward with its momentum, a stationary one drops it at its feet. A handoff costs one grenade. It stays with the slot through order changes, SWAP and RECREATE. Kill the carrier and the live grenade drops from its hand, still moving at its last speed. Confirm HUNT with the middle mouse button over empty ground for a free hunt. The double searches rooms, follows gunfire and checks the last place it saw its target.

**MOVE** · Aim the chevron at the ground or a door and confirm with MMB. A double kicks the selected door once and holds position. A key lock stays intact. If one side of a double doorway is clear, the double can use it.

**PARADOX SHOCK** · Kill a double and your vision distorts for seven seconds. Its owner sees your outline through walls for five seconds. From the third kill against the same owner in one life, you also feel a surge of pain. Aim to pick a target for PARALLEL INVASION. Otherwise, the pursuer tracks whoever you shot or whoever killed your double most recently.

**Slot 3** · Press E while standing to swap with the double in your sights or the nearest regular double. Select this slot before falling to arm LAST CHANCE. Press E once while down, even when unconscious. Without a clear choice, you sacrifice the farthest available double. A lethal headshot while standing triggers the rescue automatically. It restores full HP, costs one double and 2,000 ml of blood, and takes 400 seconds to recharge. Update both the server and clients together.

### Getting started

1. Install Z-City separately. Put the `bizarre_anomalies` folder in `garrysmod/addons/` and restart the server. Update the server and client files together.
2. Type `!bzr` in chat. Admins can select a player, toggle powers and run events. Right-click a card to check the controls. PARALLEL PARADOX requires a map with a NavMesh.
3. Choose **EN** or **RU** in the top right. Everyone can change their own language, including players without admin rights. Right-click either flag to follow the game again. In automatic mode, Russian uses RU and all other settings use EN. Your choice stays on this device across restarts and server changes.

### Язык интерфейса

Введите `!bzr` в чат. В правом верхнем углу нажмите **EN** или **RU**. ПКМ по любому флагу возвращает автоматический выбор. Если в игре выбран русский, BZR использует русский. Для остальных языков и при отсутствии настройки включается английский. Без прав администратора доступны выбор языка и весь справочник.

То же самое можно сделать в клиентской консоли командами `bz_language ru`, `bz_language en` и `bz_language auto`. Выбор сохраняется на этом компьютере после перезапуска и при смене сервера.

## DIVER DOWN

Выберите **17 — DIVER DOWN** в `!bzr`. Идите в стену для перехода. Чтобы вернуться, пятитесь или развернитесь. После 0,9 с остановки в стене начнётся автоматический возврат.

Дважды нажмите **приседание** за 0,3 с для спуска сквозь одно перекрытие. Для отмены нажмите **прыжок** до выхода. Проход занимает около четырёх секунд. Если под выходом улица, HUD покажет высоту падения в единицах Source. Действуют обычная гравитация и травмы от падения. Диагностика включается командой `bz_diver_debug 1` и выключается через `bz_diver_debug 0`.

**BLOOD RAGE** · Убрано фиксированное списание 500 мл за попадание в голову. Сохраняются штатные травмы и кровотечения Z-City. Скорость по-прежнему растёт до ×2,2, сила удара кулаком — до ×6. Состояние владельцев доступно администратору через `bz_rage_status`.

[Ограничения геометрии, диагностика и проверка на сервере](bizarre_anomalies/DIVER_DOWN.md)

## OFF AXIS

**16 — OFF AXIS** в `!bzr` даёт GRAVITY WALK. Нажмите **O** и удерживайте направление движения. Персонаж сам подхватывает стены, скругления и потолок. Смотреть можно в любую сторону. Повторное нажатие возвращает обычную гравитацию. На высоте начнётся падение.

В v0.20.3 сохраняется скорость отрыва при прыжке с зажатой клавишей движения. Alt включает медленную ходьбу, Shift + W — спринт. Компас поднят над чатом. Обновите сервер и клиентов вместе из-за изменения формата поворотов. Для проверки попаданий администратору доступна команда `bz_axis_probe ID`.

Прыжок отталкивает от текущей поверхности. В живом рэгдолле личное притяжение сохраняется. Травмы, выносливость и оружие остаются под управлением Z-City. Компас появляется сразу после выдачи и показывает текущую клавишу. Старое числовое назначение H без явного бинда на `bz_axis_toggle` один раз меняется на O. Чтобы вернуть H, введите `bz_axis_key h`. Команда `bz_axis_toggle` работает и из консоли. При совпадении с BLOOD RAGE приоритет получает OFF AXIS.

[Команды, ограничения Source и проверка вдвоём](bizarre_anomalies/OFF_AXIS.md)

## PARALLEL PARADOX

**15 — PARALLEL PARADOX** требует Z-City и карту с готовой NavMesh. Без неё меню `!bzr` объяснит причину отказа. Способность несовместима с обеими формами SCHULTZ у одного игрока.

**Alt + колесо** переключает приёмы. Нажмите **E** стоя. Для первых двух приёмов в сознательном рэгдолле нажмите **E дважды**. У владельца два общих слота. Обычные двойники бессрочны, создаются без отката и ходят по NavMesh. Наведитесь на свою копию и нажмите **СКМ**, чтобы отдать приказ, убрать её или пересоздать в этом же слоте.

**PARALLEL INVASION** занимает один слот. Противник под прицелом имеет приоритет. Без наведения сравниваются ваше последнее попадание и последняя гибель вашей обычной копии от руки другого игрока. Целью становится участник более свежего события. Мёртвые и отключившиеся пропускаются. Появление слышно всем поблизости. Первые 5 с преследователь стоит на месте и не может поглотить цель. Затем под взглядом жертвы он замедляется до шага Alt. При контакте тела схлопываются. Нарастающий сигнал погони слышит только цель. Повторное E на этом приёме отменяет погоню.

**MOVE** · Наведите галочку на пол или дверь. Подтвердите СКМ или отмените ПКМ. Копия один раз пинает выбранную дверь и переходит в HOLD. Ключевой замок выдерживает удар.

**DIMENSIONAL TRACE и PARADOX SHOCK** · Убийцу обычной копии видно владельцу сквозь стены 5 с. У самого убийцы на 7 с искажается изображение. С третьего убийства копий одного владельца за жизнь добавляется боль. Повтор обновляет эффект без сложения интенсивности.

**DEAD DOUBLE** · Нажмите СКМ на двойнике. Наведите курсор на маску **MIMIC** и сдвиньте вправо к одному из четырёх вариантов. HOLD оставляет копию на месте. STANDARD исследует новые маршруты, задерживает взгляд на прохожем на 1–3 с и убегает, если на него направить ствол. SHY уклоняется по пути к укрытию и запоминает опасные места на минуту. CURIOUS держит дистанцию и подстраивает шаг под встречного. Пока двойник видит этого игрока, его контур виден владельцу сквозь стены. Подтвердите HUNT средней кнопкой мыши мимо игрока для свободной охоты. Двойник ищет цель в поле зрения и проверяет место выстрела. Если хотите назначить цель сами, подтвердите приказ на игроке. В HUNT двойник выбивает незапертую дверь и обходит запертую. Бессмертный преследователь открывает незапертые двери. Перед запертой дверью он ищет обход, а в тупике трижды стучит и срывает дверь с петель. Имитация оружия и ENGAGE временно отключены. Обычной копии через СКМ можно передать одну осколочную или светошумовую гранату. При передаче из вашего инвентаря списывается одна граната. Смена приказа, SWAP и RECREATE сохраняют её у двойника. В HUNT граната приоритетнее пинка. При выпуске и при гибели носителя граната сохраняет скорость копии, с места падает рядом.

**Третий слот** · На ногах E выполняет DIMENSIONAL SWAP с обычной копией под прицелом или с ближайшей. Подмена мгновенная. Тоннель длится 0,224 с, эффект видит и слышит только владелец.

Выберите третий слот **до падения**. В рэгдолле нажмите **E один раз**, даже без сознания. LAST CHANCE расходует выбранную копию, без наведения — самую дальнюю с безопасным выходом. На ногах спасение срабатывает автоматически только при мгновенно смертельном попадании в голову. Восстанавливаются максимальные HP, теряется 2 000 мл крови, откат 400 с. Старые травмы остаются.

[Управление, приказы, команды и проверка на сервере](bizarre_anomalies/PARALLEL_PARADOX.md)

## TIME STOP

**14 — TIME STOP** доступна в `!bzr`. По умолчанию используется **J**. TIME STOP и MANDOM можно выдать разным игрокам. Совмещение у одного владельца заблокировано. За пережитую боевую травму остановка развивается от 2 до 6 секунд. Z-City обязателен. Две записи из предоставленного архива Z-Stands включены в аддон с разрешения пользователя.

[Баланс, команды, взаимодействия и сценарии проверки](bizarre_anomalies/TIME_STOP.md). Проверки вне игры не подтверждают работу Source на живом сервере.

## SCHULTZ II · тестовая сборка после v0.15.1

**SCHULTZ II.** В пятом слоте два преследующих глаза. В шестом накопите пять печатей для немедленного приговора. FINAL REQUIEM начинается с падения и 6,5 секунды в Бездне. Срок подавления остаётся 30 секунд. Для облика смонтируйте `models/skum/player/scurvy.mdl` на сервере и клиентах. [Интерактивный просмотр](preview/Final_Requiem.html) · [Проверка в игре](bizarre_anomalies/SCHULTZ_II.md)

**Новый HUD SCHULTZ II.** Пять камор показывают реальное состояние REQUIEM. При перерождении барабан становится карманными часами. Печати цели видны отдельно под прицелом. Обновляйте серверные и клиентские файлы вместе.

[Скачать интерактивный HTML](preview/Memento_Mori.html) · [Восемь приёмов](preview/abilities.jpg) · [Перезарядка](preview/cylinder.jpg) · [REINCARNATION](preview/reincarnation.jpg) · [Настройки и ресурсы](bizarre_anomalies/MEMENTO_MORI.md)

Откройте скачанный файл в браузере. В демонстрации выберите номер 1–8 и нажмите E. Пробел имитирует выстрел, R запускает перезарядку, Esc прерывает её. Кадры сняты в браузере. При установке обновите сервер и клиентские файлы вместе, так как изменился формат `bz_rev_state`.

![Предпросмотр Memento Mori в браузере](preview/memento-mori.jpg)


**Полная версия.** SCHULTZ II (№ 13) доступен через `bzr` при подключённых Z-City и WFA с `weapon_revolverequiem`. В серверной сборке до одобрения автора остаются первая форма и ранее выпущенные аномалии. Не устанавливайте обе сборки одновременно.

**Левый Alt + колесо** выбирает один из восьми приёмов. Для EYES OF THE ABYSS удерживайте E 1,2 с. Для FIVE SOULS один раз нажмите E. Пятая ручная печать сама выстрел не запускает. В сознательном рэгдолле дважды нажмите E. Для глаз удерживайте второе нажатие. Восьмой слот — NOT SO FAST II. REINCARNATION вызывается через меню Q, в том числе в сознательном рэгдолле. Автоматический цикл занимает от двух секунд, точка подбирается у места взрыва.

[Баланс, команды, проверка и ограничения SCHULTZ II](bizarre_anomalies/SCHULTZ_II.md)

**№ 12 · SCHULTZ — FORM I**. Выдайте аномалию через `bzr`. HAWK EYE показывает открытые участки лучей даже из-за угла. Стена закрывает луч, а первое препятствие на его пути останавливает его. SCHULTZ легче переносит боль, достаёт персональный револьвер за 0,3 с и лучше контролирует отдачу. Шесть камор и бесконечный резерв .357 Magnum сохранены.

**Левый Alt + колесо** переключает приёмы. Вверх — предыдущий, вниз — следующий. Без Alt колесо работает как обычно. Порядок слотов — QUICK DRAW → PIPE BOMB → RICOCHET → NOT SO FAST → SIX IN ONE. Стоя нажмите **E** один раз. В сознании в рэгдолле нажмите **E дважды за 0,3 с**. Одиночное E остаётся у Z-City. При падении QUICK DRAW выключается, остальные приёмы и обе пассивные способности доступны. **ЛКМ** стреляет, **R** перезаряжает.

**QUICK DRAW** в активной стойке автоматически расходует одну камору при доставании огнестрельного, холодного оружия или взрывчатки в пределах экрана и открытой траектории до головы. Револьвер при этом остаётся убранным. При наведении настоящего ствола с любого направления (включая рэгдолл) SCHULTZ мгновенно достаёт револьвер, автоматически разворачивается к туловищу и сопровождает цель до 0,65 с; стреляет только игрок по ЛКМ. Доставание вне экрана без наведения не вызывает реакции. После одной реакции снова нажмите E. Подход с уже доставленным холодным оружием сохраняет разворот без автоогня.

RICOCHET помечает только заряженные каморы. После дозарядки новые патроны остаются обычными. Откат 40 секунд отсчитывается от расхода последнего специального патрона.

**SIX IN ONE** подготавливает полный барабан для одного выстрела по ЛКМ. В v0.14.0 выстрел и продолжения используют штатный FireLuaBullets Z-City с локальным исключением из PhysBullets_ReplaceDefault. Результат за стеной зависит от геометрии, материала и активного обработчика сервера. Выстрел опустошает шесть камор, отбрасывает стрелка, может выбить обычную дверь и запускает откат 30 с. Режим несовместим с RICOCHET. Пока барабан подготовлен, QUICK DRAW и NOT SO FAST не расходуют его. Для оригинального звука подключите ресурсы WFA. При их отсутствии предусмотрен запасной звук.

**BLOOD HUNTER** на 0,5 с показывает владельцу силуэт лично раненного им игрока при следующем успешном самолечении. Повторное лечение требует нового ранения. Несколько ранений до лечения дают одну отметку.

[Механики, ограничения, команды и проверка SCHULTZ](bizarre_anomalies/SCHULTZ.md)

## Bizarre Anomalies v0.12.11 — INESCAPABLE FATE

В WONDER OF U осталось 35 событий. После начала конфликта укрытие за ближайшей стеной сохраняет проклятие. Для полного отхода нужно прекратить погоню и удалиться дальше 1800 единиц на 3 с. В LAST CALAMITY физические события планируются каждые 0,6–1 с в течение 12 с. FRIENDLY FIRE проверяется отдельно каждые 0,15 с.

**ЛКМ** — OMEN. **ПКМ по игроку** — CALAMITY MARK. **ПКМ без цели** — INEVITABLE FATE. Пассивная защита сохраняется при смене оружия. Первый успешный вызов выдачи WONDER OF U за жизнь сопровождается личным звуком владельца.

[Правила, архитектура, все происшествия, звуки, команды и проверка на сервере](bizarre_anomalies/INESCAPABLE_FATE.md)

## Установка

Установите Z-City отдельно. Замените папку `garrysmod/addons/bizarre_anomalies/` одноимённой папкой из архива, затем перезапустите сервер. Для проверки SCHULTZ откройте `bzr`, выдайте аномалию № 12 и используйте `bz_schultz_debug_set 1` и `bz_schultz_list` в консоли администратора.

[История изменений](CHANGELOG.md)

## Проверка на тестовом сервере

Включите `bz_wou_debug_set 1`. По команде `status` найдите UserID владельца A и преследователя B. Используйте `bz_wou_status A B`, `bz_wou_director_stats A B` и `bz_wou_force_last A B`. Принудительный LAST расходует применение за жизнь. Завершите проверку командой `bz_wou_debug_set 0`.

## История версий

### v0.12.10 — CRUEL FATE

Введены контекстный выбор событий и отдельный звук первой выдачи. Следующие разделы описывают предыдущие версии.

### v0.12.9 — LAW OF PURSUIT

Введены учёт намерения до атаки, проверка инициатора конфликта и последняя защита на 12 секунд. Сведения ниже относятся к предыдущим версиям.


### v0.12.8 — CALAMITY STABILITY AUDIT


Текущая сборка основана на переданной v0.12.7. В реестре WONDER OF U осталось 39 событий. OMEN показывает направление одной главной угрозы относительно камеры, сопровождается коротким звуком и гаснет при потере цели. Обновлены перехват атаки, работа с Z-City, ограничение и очистка физических эффектов. Требуется проверка на сервере Garry’s Mod.

[Аудит, реестр, команды и 30 игровых проверок](bizarre_anomalies/AUDIT_V0128.md)

---

Архивные параметры ниже относятся к соответствующим версиям.

## v0.12.7 — CURSE ENGINE REWORK (архив)

42 бедствия. Основная защита перенесена в StartCommand/SetupMove, оружейные отказы отделены от планировщика физических бедствий, CALAMITY сохраняется после рэгдолла, исправлена синхронизация барабана револьвера, усилены возврат гранат и FRIENDLY FIRE. 144 mock-проверки, 152 проверки с извлечёнными функциями Z-City и клиентские тесты прошли. Реальный GMod не запускался. Подробности и ограничения: `HOTFIX_V0127.md` в папке аддона.

## v0.12.6 — CALAMITY HOTFIX (предыдущая сборка)

42 бедствия. Исправления реакции до выстрела, возврата гранат, FRIENDLY FIRE, медикаментов, свободного оружия, OMEN и клиентского HUD. Тесты и ограничения: `bizarre_anomalies/HOTFIX_V0126.md` (внутри папки аддона — `HOTFIX_V0126.md`). Игровой сервер не запускался.

## v0.12.5 — Z-CITY COMPATIBILITY

Исправления v0.12.4 по предоставленным исходникам Z-City `80016e7`: возврат нативных гранат и метательного оружия с учётом collision owner; перехват фактического замаха; штатные коробки потерянных патронов и NWInt магазина; уточнённый FRIENDLY FIRE. 41 бедствие. 68 mock-проверок, 76 проверок с извлечёнными нативными методами Z-City, клиентский тест пройдены. Запуск GMod не выполнен. Старые разделы ниже — история версий; их ограничения могут быть устаревшими. См. `bizarre_anomalies/ZCITY_COMPATIBILITY.md` (внутри папки аддона — `ZCITY_COMPATIBILITY.md`).

## v0.12.4 — INESCAPABLE CALAMITY (test build)

- ПКМ по игроку ставит скрытую метку без очков и эффектов до атаки. Метка сохраняется до смены цели, смерти, сброса или конца раунда. ПКМ без цели сохраняет прежнее усиление активных преследователей.
- Первый выстрел помеченной цели на совместимой HG базе перехватывается до появления пули; CALAMITY 60. Первое подтверждённое нападение непомеченного игрока не блокируется, активируется уровень 100. Отступление −2/с, память 180 с, возвращение восстанавливает до 75, новая атака — 100. Самооборона сохраняется.
- Гранаты известных классов HG и `ent_throwable` возвращаются изменением скорости исходной сущности через 0,10 с. Без пропа-посредника, без копирования и изменения взрывателя. GRENADE SLIP оставляет гранату у бросившего. Нативные траектории и попадание возвращённого оружия проверяются в игре.
- FRIENDLY FIRE срабатывает при обычном естественном наведении; один выстрел полуавтоматического или до трёх автоматического оружия, расход настоящего боезапаса, без изменения прицела. Для отложенных физических пуль применяется ограниченная по времени эвристика атрибуции.
- Добавлены returning_weapon, magazine_failure, empty_hope. Всего 41 зарегистрированное бедствие. Боеприпасы при соответствующих эффектах уменьшаются через SetClip1 и SetAmmo, физических подбираемых патронов пока нет. Клин устраняется через R (0,65 с, аварийный таймаут 8 с).
- Уменьшены ограничения траекторий пропов, усилены контакты с нативным рэгдоллом, CHAIN REACTION запускает до четырёх независимых объектов. BLACKOUT имеет резервное падение с дезориентацией. LAST CALAMITY повышает приоритет реакции на попытку добивания, сохраняя ограничения сторонних аномалий. Для автомобиля сохраняется проверка открытого пространства; при застревании после запуска очищается. EXPLOSIVE ACCIDENT пока использует прежний редкий map breakable; UNFORTUNATE DISCHARGE остаётся выпадением оружия.
- Включение диагностики из админ-консоли: `bz_wou_debug_set 1` (серверный `bz_wou_debug 1` также сохранён). `bz_wou_list`, `bz_wou_status`, `bz_wou_force`, `bz_wou_setscore`, `bz_wou_test` сохранены.
- Проверки Lua 5.4 с подменёнными GMod/HG API: `tests/wou.lua` и `tests/wou_client.lua`. Старый набор проверок v0.12.3 сохранён как `tests/wou_v0123_legacy.lua.txt`: его прежние ожидания несовместимы с новой моделью. Игровой сервер и исходники Z-City в архиве отсутствуют; фактическая совместимость, физика и визуальные эффекты требуют проверки непосредственно в игре. Другие аномалии не изменялись.

# Bizarre Anomalies · v0.12.3 — LAW OF CALAMITY

Аддон для Garry’s Mod с обязательной зависимостью от Z-City. Установка — заменить папку `garrysmod/addons/bizarre_anomalies` целиком. Меню администратора открывают через `!bzr` или консольную команду `bzr`. Аварийный сброс — `bz_reset`.

В **v0.12.3** WONDER OF U реагирует на атаки в момент их начала. В реестре 35 бедствий. На пустых картах аномалия может использовать временные физические предметы. FRIENDLY FIRE, LOST HOPE и FATAL THROW привязаны к действиям игроков. Для UNFORTUNATE DISCHARGE доступно выпадение оружия без выстрела. [Баланс, ограничения, команды и проверка в игре](WONDER_OF_U.md).

В **v0.12.2** ПКМ WONDER OF U накладывает скрытую CALAMITY MARK на видимого игрока до 1000 единиц. Метка длится 30 с, первые 10 с действует INEVITABLE FATE. Обновляйте сервер и клиенты одновременно, формат сообщения HUD изменился. [Баланс, команды администратора и проверка метки](WONDER_OF_U.md).

В **v0.12.1** WONDER OF U вошла в основную ветку. Во время TIME ERASURE под ногами владельца собирается исходная поверхность карты. Вокруг неё остаётся багровое пространство. Клиентские команды `bz_erasure_floor_radius 112` и `bz_erasure_floor_transition 88` задают размер восстановленной области и ширину перехода в единицах Source.

| № | Аномалия | Раздел меню |
|---|---|---|
| 01 | THICC ASS | Аномалии |
| 02 | Blood Voice | Аномалии |
| 03 | MIRROR DAMAGE | Оружие |
| 04 | DOOR PARADOX | Ивенты |
| 05 | MANDOM | Аномалии |
| 06 | DEBT | Аномалии |
| 07 | PUPPET MASTER | Оружие |
| 08 | BLOOD RAGE | Аномалии |
| 09 | STYLISH EVADE | Аномалии |
| 10 | TIME ERASURE | Оружие |
| 11 | [WONDER OF U](WONDER_OF_U.md) | Оружие |

[История версий](bizarre_anomalies/README.md) · [Контекст разработки](PROJECT_CONTEXT.md) · [Управление и проверка WONDER OF U](WONDER_OF_U.md)
