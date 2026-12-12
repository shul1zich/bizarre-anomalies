# v0.12.6 — CALAMITY HOTFIX

Based on the supplied v0.12.5 ZIP and Z-City-main(2).zip (previous source revision 80016e7). No external Z-City files changed.

## Changes

- Before-shot protection now covers both native Shoot and PrimaryAttack on the held instance. Weapon recognition no longer requires exact function identity against stored base definitions. The first marked attack is intercepted; an unmarked first attack still proceeds and awakens CALAMITY. A bounded, unobstructed near-miss cone recognizes credible missed attacks. An incompatible HG attack with a magazine can instead lose its loaded rounds before the native action. Native ammo pickup is used if supported.
- Reactive misfire is the primary outcome, not full magazine loss. Shot defense has independent high probabilities (at least 85%, 97% at >=95 CALAMITY); rare 12% ammunition-loss branch at >=65. Retain self-defense exemption. No guaranteed immunity.
- Critical grenades/throwables within 1800 Source units of the owner can return without an exact direct trajectory or shared cooldown. Native throw initialization is captured and owner fallback is supported. The same projectile retains the fuse/attribution. Grenade slip remains separate. First unmarked attacks remain allowed.
- `bz_wou_setscore` sets awakened/active state, peak and 30-second test evidence, not just a number. `force` replaces prior pending tests. FRIENDLY FIRE accepts inherited/overridden HG weapons and PhysBullet, does not require an equip event; its third actor can also have CALAMITY. Dedicated actor/target cooldowns still apply in normal play. Detailed candidate rejection reasons in diagnostics. Native forced single shot or up to 3 rounds (automatic), actual ammo consumption. An NPC entity is not a player UserID; `bot` players can be targets.
- Accidental discharge accepts a stationary loaded weapon and PhysBullet; native override path validates ownership, cadence and real ammo. No artificial camera control.
- Medicine recognized by native Medicine inventory slot or Heal and mode state; equip/use no longer depends on inventory cache, deploy completion or global incident gap. Native hg.drop retains the real item.
- Unfortunate discharge now monitors the dropped real SWEP. New `loose_weapon` incident selects existing unowned nearby HG weapons. Ownerless shot uses the engine bullet API, not owner-dependent native HG FireBullet; one real round is spent, NWInt synchronized, real muzzle attachment used if available, local direction toward legs with unobstructed path. Loose weapons may also fly physically. Critical impacts have increased velocity and lower native-ragdoll threshold; other prop planning retained.
- OMEN sends bearing, no target ID or position, and rotates an arrow locally according to the current view. Threat selection breaks equal-score ties by distance. Client ammo HUD guard skips the exact Z-City `DrawAmmoMetods.Default` call for invalid/non-ammo-capable owners, including newly created SWEPs. No change to the underlying dependency files.

## Verification

Run from the addon directory using standard Lua 5.4 (or texlua):

```
lua tests/wou.lua
python tests/zc_native_fixture.py /path/to/Z-City-main /tmp/zc126_fixture.lua
BZ_ZCITY_FIXTURE=/tmp/zc126_fixture.lua lua tests/wou.lua
lua tests/wou_client.lua
```

Executed: 14 Lua source files syntax checked, 94 mock assertions, 102 assertions with extracted native Shoot/PrimaryAttack/PrimaryShoot/Draw, grenade Throw, tomahawk CustomAttack2 and ammo Use; client tests passed (including missing GetAmmoCount). Tests use simulated engine API; this is not a launched GMod server. No proof of actual network prediction, ragdoll impact, bullet collision or grenade VPhysics. Ownerless bullet path uses engine API rather than full native HG ballistic adapter. Some nonstandard projectile/ammo SWEPs remain unverified. Ammo without a registered native pickup may be removed without a physical pickup. The client may briefly predict a shot before authoritative server reconciliation; hidden mark is not sent to the target. Ordinary NPC entities are not supported as pair targets. No GitHub commit/push performed.

## Manual regression sequence

Use `status` to confirm owner O, attacker T, third player A. `bz_wou_debug_set 1`. Mark a neutral player and confirm no effects. First aimed or near-miss shot should consume no round and cause a click; without a mark the first shot is allowed. `bz_wou_setscore O T 100` should report pursuit=true. Test grenade return repeatedly without force, then `bz_wou_force O T return_to_sender` followed by native throw. Test `bz_wou_force O T friendly_fire A` with a loaded third player's gun aimed at T (not O), `accidental_discharge`, `medicine_drop` with the medical item selected, `unfortunate_discharge` with loaded gun and `loose_weapon` next to dropped SWEP. Inspect `bz_wou_status O T` for reaction/path/source/contact and detailed refusals. Test the HUD error while a dropped gun or NPC-owned gun is visible. Record real observations; `executed` means adapter ran, not proof of physical hit.
