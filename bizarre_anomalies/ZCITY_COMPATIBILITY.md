# Bizarre Anomalies v0.12.8 — CALAMITY STABILITY AUDIT

Текущая сборка основана на переданной v0.12.7. В реестре WONDER OF U осталось 39 событий. OMEN показывает направление одной главной угрозы относительно камеры, сопровождается коротким звуком и гаснет при потере цели. Обновлены перехват атаки, работа с Z-City, ограничение и очистка физических эффектов. Требуется проверка на сервере Garry’s Mod.

[Аудит, реестр, команды и 30 игровых проверок](AUDIT_V0128.md)

---

Ниже сохранена история предыдущих сборок. При расхождении параметров ориентируйтесь на аудит v0.12.8.

# v0.12.5 — Z-CITY COMPATIBILITY

База аддона: локальная v0.12.4 INESCAPABLE CALAMITY. Зависимость сверена с загруженным `Z-City-main(2).zip`, commit `80016e74af5d7863c432d53ed73be2be7d94523f`. Z-City не модифицировался и не включён в архив аддона.

## Исправления

- Гранаты: нативный `weapon_hg_grenade_tpik:Throw` (включая наследников M67, F1, RGD5, Type59, HL2, flashbang, pipebomb, smoke), наблюдение той же сущности после инициализации; направление меняется без пропа-посредника. Сохраняются `timer`, `owner`, `owner2`. Сбрасывается только engine owner при возврате, чтобы не игнорировать столкновение с бросившим.
- Метательное оружие: нативный `ent_throwable` сохраняет `wep`, Lua owner, параметры урона и подбора. Для возвращения снимается временное исключение столкновения с владельцем, скорость не ниже 500, при AeroDrag корректируется угол полёта. Реальный источник `PhysicsCollide` игнорирует скорости ниже 400.
- FRIENDLY FIRE: учитывается `GetWeaponEntity()` и фактическое положение дула; используются настоящие `PrimaryAttack`, `Shoot`, `PrimaryShoot`, `Draw`, `Primary.Wait`, `RealAutomatic` и доступный магазин. Один или до трёх выстрелов.
- Боеприпасы: синхронизация `SetNWInt("Clip1", ...)`, нативный резерв `SetAmmo`. MAGAZINE FAILURE, EMPTY HOPE создают подбираемую `ent_ammo_<internal key>` с точным количеством потерянных патронов при доступном зарегистрированном классе и свободном месте. Если коробку нельзя создать, боеприпас всё равно списывается; диагностируется `pickup=false`.
- Холодное оружие: нативный `weapon_melee:Attack` возвращает trace до применения урона в Think. Перехват конкретного экземпляра обрабатывает фактическое попадание; при успешном срыве замаха возвращает nil, сбрасывает `InAttack`. Восстановление метода при смене оружия, смерти, сбросе. Специальные метательные secondary attacks не принимаются за обычный замах. `hg.drop` использует тот же SWEP с отложенным DropWeapon; наблюдение учитывает это.
- Физика: расширено допустимое расстояние для обратного удара выпавшим оружием, усилен импульс; снижён порог подтверждённого контакта для падения, допускается более близкая точка запуска в помещении.

## Проверки

- Синтаксис 17 Lua файлов (модули WOU, конфиг, сервер, клиент и два теста).
- `texlua tests/wou.lua`: 68 утверждений, mock API.
- `python tests/zc_native_fixture.py /path/to/Z-City-main /tmp/zc_fixture.lua` и `BZ_ZCITY_FIXTURE=/tmp/zc_fixture.lua texlua tests/wou.lua`: 76 утверждений, включая непосредственно извлечённые из предоставленного Z-City функции Shoot, PrimaryAttack, PrimaryShoot, Draw, Throw, CustomAttack2 (томагавк) и ammo_base:Use. GLua операторы `!`/`!=` и комментарии `//` адаптированы для standalone Lua; остальная логика этих функций сохранена. Сущности, VPhysics, сеть, таймеры и GMod API тестируются через подмены.
- `texlua tests/wou_client.lua`: прошёл; HUD, управление, боезапас, звук и очистка.

## Не подтверждено в живой игре

Garry’s Mod/SRCDS и его ресурсы не запускались. Реальные столкновения, AeroDrag, визуальный результат, лаг-компенсация, сетевой prediction и все 41 бедствие целиком не проверены. Поддержка нестандартных SWEP с собственным Shoot/PrimaryShoot по-прежнему ограничена. EXPLOSIVE ACCIDENT остаётся редким событием с разрушаемым объектом карты; UNFORTUNATE DISCHARGE по-прежнему выпадение без выстрела после выпадения. BLACKOUT использует резервный рэгдолл при отсутствии безопасного нативного физиологического порога.

## Файлы Z-City, использованные при проверке

- `weapons/homigrad_base/shared.lua` — SHA256 `a36b00acf22030993c86b3fc153315262a0a78480b19d614df729bd6cc7586a4`
- `weapons/homigrad_base/sh_bullet.lua` — SHA256 `1270a1ef4be0b8e502b1f73fcec5c6aabc99215bfe04efe4d0fa7b2dff19058c`
- `weapons/homigrad_base/sv_drop.lua` — SHA256 `9dee64f4ffc61d41a7d6c345e2d75756a422a143fa6775c04067a9c3a626c5a1`
- `weapons/weapon_hg_grenade_tpik.lua` — SHA256 `1897e2e69b40792a1782826baf38178d67a64fadbc88d9331d6f952cda1aad6d`
- `weapons/weapon_melee.lua` — SHA256 `18712f9829b37e14187d21e8e31f9ba8693350fe9e5e3fde6640971406625360`
- `weapons/weapon_tomahawk.lua` — SHA256 `98823ababcfc0835760320d780b3990a8058b274fd3cfe92dc70261c133f26ec`
- `entities/ent_throwable/init.lua` — SHA256 `2f23ec047b5caa3374f8927e9ff46385e019f8054fb2b06278a42c40743f305e`
- `entities/ammo_base/init.lua` — SHA256 `50338c73e53ccbea45c1e47104de5d8bade1dde84b9524f632c2df8953287d6c`
- `homigrad/sh_ammostuff.lua` — SHA256 `69aa7eff83c52e5b1fab4b12e09207abd47712adb74d32b6b75cd784d10a15f9`
- `homigrad/sv_inventory.lua` — SHA256 `2e2556732670b6107e8d81bbcfa723e6d44eb3121712b2a1af4b0ea63d861355`
- `homigrad/fake/sv_tier_0.lua` — SHA256 `46e2e89eae2fb76e3fabe2436bfecec089db370cd0ae11a880f791a15134abd3`
