# 18 — INVERSE

## Как играть

Выберите **18 — INVERSE** в `!bzr`. Защита от кулаков и пинков действует сразу. Чтобы сменить категорию, возьмите в руки **INVERSE**. ЛКМ поднимает защиту на один сегмент за 3 с, ПКМ опускает за 1,5 с. Удерживайте кнопку, чтобы пройти несколько сегментов подряд. Полный подъём занимает 21 с.

До завершения шага защищает прежний сегмент. Смена оружия, отпускание кнопки, одновременное нажатие обеих кнопок, падение в рэгдолл или потеря сознания прерывают незаконченный шаг. Можно достать любое другое оружие и пользоваться достигнутой защитой.

С последнего завершённого шага каждые 9 с защита сдвигается влево. Короткие нажатия и заблокированные попадания не меняют срок. Если истощение опередило зарядку, текущий шаг начинается заново от нового сегмента. В момент точного совпадения двух событий засчитывается законченный ручной шаг. На восьмом сегменте отпустите ЛКМ перед следующей зарядкой. Даже с зажатой кнопкой шкала опустится с 08 до 01 за 63 с. На 01 таймера нет.

Внизу экрана бирюзовым отмечена действующая защита. Выберите INVERSE, чтобы развернуть панель и увидеть множители урона. Вспышка на силуэте входящей атаки отмечает блок бирюзовым и усиленный урон розовым.

Зелёная полоса заполняется слева направо вместе с силуэтом следующей категории. Когда повышение завершено, вы слышите TOKEN. Красная полоса и текущий силуэт опустошаются справа налево за 1,5 с при ручном снижении или за 9 с при естественном. Если спад наступит раньше завершения ручного шага, вы увидите время до спада. В последние 2 с панель слегка пульсирует.

При выборе WONDER OF U, TIME ERASURE и других способностей, занимающих это место, панель временно скрывается. Защита и отсчёт продолжают работать. Во время FINAL REQUIEM защита подавлена, но отсчёт идёт.

## How to play

Select **18 — INVERSE** in `!bzr`. You start immune to punches and kicks. Equip **INVERSE** to change your immunity. Hold primary fire for 3 seconds per step up, or secondary fire for 1.5 seconds per step down. Your current protection stays in place until the next step clicks in. Switch back to a gun whenever you like.

The teal icon marks the category you block. Draw INVERSE to see the incoming damage multipliers. Watch the timer. Every 9 seconds you slip one step toward fists, even if you get knocked out. Tapping the controls or taking hits won't reset the clock. At the top, release primary fire before charging again. Keeping it held will let the whole bar drain in 63 seconds. Fists stay active indefinitely at the bottom.

The green bar fills from left to right inside the next weapon icon and along the bottom of the panel. Only you hear TOKEN when you move up a tier. The red bar and your current icon empty from right to left. If your protection will decay before you can finish a manual step, the timer shows that drop first. A teal flash means you blocked a hit. Pink means it hit harder.

The panel makes room for active abilities like WONDER OF U and TIME ERASURE. Your protection and timer keep running while the panel is hidden.

Choose carefully. With explosives blocked, one punch can tear you apart. Switch to fists and a grenade can do the same.

## Категории / Categories

| № | Category | Категория | Примеры |
|---|---|---|---|
| 01 | Fists | Кулаки | Hands, Cool Hands, LegKick |
| 02 | Light melee | Лёгкий ближний бой | Бутылка, ножка стула, кирпич |
| 03 | Heavy melee | Тяжёлый ближний бой | Кувалда, топор, SOG SEAL 2000 |
| 04 | Light firearms | Лёгкое огнестрельное | ПМ, Glock 17, .22 LR |
| 05 | Medium firearms | Среднее огнестрельное | UZI, Desert Eagle, SCHULTZ I .357 |
| 06 | Heavy firearms | Тяжёлое огнестрельное | АК, ДШК, SIX IN ONE B32, SCHULTZ II REQUIEM |
| 07 | Shotguns | Дробовики | Дробь, пуля и травматический патрон 12/70 |
| 08 | Explosives | Взрывчатка | Гранаты, RPG, Metal Debris |

| Расстояние / Gap | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|---|
| Урон / Damage | ×0 | ×1.25 | ×1.6 | ×2.1 | ×2.8 | ×4 | ×6 | ×10 |

Расстояние — абсолютная разница двух номеров. Пример для защиты 05 и атаки 07 даёт разницу 2 и множитель ×1,6. Разница 7 вызывает катастрофическую инверсию с отбрасыванием и потерей конечностей. Сервер применяет множитель к входящему урону до расчёта физиологии. Броня и место попадания по-прежнему влияют на результат. Старые раны, кровотечения, падение, удушье, яд и столкновения с картой идут своим ходом.

## Диагностика / Admin console

Use `status` to find the player's numeric **UserID**. The examples use player 3. Damage traces go to the **server console**. The logged result is the damage passed to Z-City before armor and injury calculations.

| Команда | Назначение / Purpose |
|---|---|
| `bz_inverse_status 3` | Сегмент, направление, время, SWEP и подавление / Current state |
| `bz_inverse_set 3 8` | Установить сегмент 01–08 / Force a tier from 1 to 8 |
| `bz_inverse_classify` | Проверить своё оружие / Check your equipped weapon |
| `bz_inverse_classify 3` | Проверить оружие другого игрока / Inspect a player's weapon |
| `bz_inverse_debug 1` | Включить журнал атак / Enable damage logging |
| `bz_inverse_debug 0` | Отключить журнал / Stop logging |

В журнале `raw` показывает входящий урон, `result` — урон перед расчётом Z-City. При иммунитете результат равен нулю. Команда классификации проверяет штатный боеприпас в руках. Для специального выстрела или осколка смотрите строку конкретного попадания.

## Проверка на сервере

1. Выдайте INVERSE двум игрокам. Выберите разные сегменты. Проверьте подсказки RU/EN, смену языка и расположение панели внизу экрана с открытым чатом, OFF AXIS и SCHULTZ II.
2. Проверьте подъём за 21 с с семью сигналами TOKEN только у владельца, отпускание ЛКМ до завершения очередного шага и спад с восьмого сегмента за 63 с при удержании ЛКМ. Повторите в рэгдолле, без сознания и после смены оружия.
3. Включите журнал. Сравните попадания в голову и грудь с бронёй, без брони и в рэгдолле. При совпадении категории проверьте кровь, органы, кости, боль и состояние сознания. Проверьте, что старые раны продолжают кровоточить.
4. Используйте Hands, LegKick, брошенный топор, UZI, оружие WFA, обе формы SCHULTZ, B32, дробь, пулю 12/70, взрыв и осколки. Сравните реальные попадания с журналом. Каждая дробина считается отдельно.
5. Проверьте оба направления 01 ↔ 08 на свежих персонажах. Наблюдатель должен увидеть фрагменты, а владелец — разрушение шкалы. Сравните выжившего и погибшего при первом попадании.
6. Проверьте отложенный урон DEBT и TIME STOP, отражение Mirror Damage, совместную работу с BLOOD RAGE, подавление FINAL REQUIEM и последующее восстановление. Снимите аномалию во время зарядки, затем проверьте смерть, отключение и смену раунда.
7. На сегменте 05 выберите WONDER OF U или TIME ERASURE. Подождите 10 с и смените оружие. Проверьте, что вернулась панель с сегментом 04 и остатком второго отсчёта. Повторите при открытом чате.
8. Проверьте правую кисть от первого лица и со стороны на разных моделях. Пройдите цикл INVERSE → оружие → рэгдолл → подъём → INVERSE. Проверьте углы мизинца, запястье и восстановление хвата.
