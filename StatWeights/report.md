# Preset numbers: before and after

Written by `build.py` from `presets.toml`. Simulator data: v1.0.38 (commit 694f13b), collected 2026-12-11.

The simulated numbers describe a level 60 character in pre-raid gear fighting a raid boss, and each
is the worth of the next point: hit, for one, counts for little where the build's gear already has
all the hit it can use.

- **now**: the preset in the addon today.
- **new**: what `build.py` makes of the simulator's weights and `presets.toml`.
- **±**: the 90% range of a simulated number.
- **from**: `sim` simulated, `hand` set by hand in `presets.toml`, `= x` copied from another stat.
- **each build**: the simulated number of each build, in the order named above the table; `-` where a
  build has none.

Tanks: threat counts 0.5, damage taken 0.5 and the worst burst 1, the burst first scaled by 0.36 (the factor that makes armor count the same there as under damage taken, over every tank build).

## Druid: Balance (`druid_balance`)

Simulated as `druid/balance`. Builds: Default. Anchor: `spelldmg` = 1.

Wrath and Starfire: Arcane and Nature damage each count for the part of the casting they are in.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| sta | 0.5 | 0.25 |  | hand |
| int | 1 | 0.22 | 0.06 | sim |
| spi | 0.4 |  | 0.05 | sim: nothing |
| crit | 0.8 | 0.68 | 0.06 | sim |
| hit | 0.8 | 1.1 | 0.10 | sim |
| haste | 0.6 | 0.96 | 0.10 | sim |
| spelldmg | 1.2 | 1 | 0.00 | sim |
| sd_arcane | 0.6 | 0.64 |  | sim |
| sd_nature | 0.6 | 0.36 |  | sim |
| crit_spell | 0.8 | 0.68 |  | = crit |
| hit_spell | 0.8 | 1.1 |  | = hit |
| spellpen | 0.2 | 1.9 | 0.03 | sim |
| mp5 | 1 | 0.075 | 0.07 | sim |
| mana | 0.05 |  |  | gone: not simulated, not in the recipe |
| armor | 0.01 | 0.005 |  | hand |
| armor_bonus | 0.01 | 0.005 |  | hand |
| health |  | 0.025 |  | hand |
| sp | 1.2 | 1 |  | = spelldmg + heal |

## Druid: Feral Cat (`druid_cat`)

Simulated as `druid/feralcat`. Builds: Default. Anchor: `str` = 1.

A weapon's damage counts in cat form, whatever the kind of weapon.

- In hand: Default: twohand.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| str | 1 | 1 | 0.00 | sim |
| agi | 1 | 1.2 | 0.05 | sim |
| sta | 0.5 | 0.25 |  | hand |
| int | 0.2 |  |  | gone: not simulated, not in the recipe |
| spi | 0.1 |  |  | gone: not simulated, not in the recipe |
| ap | 0.5 | 0.41 | 0.00 | sim |
| feral_ap | 0.5 | 0.41 |  | = ap |
| crit | 1 | 0.97 | 0.05 | sim |
| crit_melee | 1 | 0.97 |  | = crit |
| hit | 1 | 0.88 | 0.10 | sim |
| hit_melee | 1 | 0.88 |  | = hit |
| haste | 0.5 | 0.45 | 0.10 | sim |
| expertise | 0.8 | 0.84 | 0.10 | sim |
| armorpen | 0.4 | 0.15 | 0.00 | sim |
| mp5 | 0.4 |  |  | gone: not simulated, not in the recipe |
| mana | 0.02 |  |  | gone: not simulated, not in the recipe |
| armor | 0.02 | 0.005 |  | hand |
| armor_bonus | 0.02 | 0.005 |  | hand |
| def | 0.1 |  |  | gone: not simulated, not in the recipe |
| dodge | 0.2 |  |  | gone: not simulated, not in the recipe |
| health | 0.05 | 0.025 |  | hand |
| hp5 | 0.3 |  |  | gone: not simulated, not in the recipe |
| weapondmg |  | 2.9 | 0.01 | sim |
| dps_melee |  | 3.6 | 0.01 | sim |

## Druid: Feral Bear (`druid_bear`)

Simulated as `druid/feralbear`. Builds: Default. Anchor: `sta` = 1.

A bear cannot parry or block. Bear form multiplies the armor on gear, and a weapon's damage counts in the form.

- In hand: Default: twohand.
- Counted: threat 0.5, damage taken 0.5, burst 1; the burst first scaled by 0.36.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| str | 0.3 | 0.47 | 0.00 | sim |
| agi | 0.5 | 0.81 | 0.08 | sim |
| sta | 1 | 1 | 0.04 | sim |
| ap | 0.15 | 0.21 | 0.00 | sim |
| feral_ap | 0.15 | 0.21 |  | = ap |
| crit | 0.2 | 0.38 | 0.01 | sim |
| crit_melee | 0.2 | 0.38 |  | = crit |
| hit | 0.4 | 0.6 | 0.12 | sim |
| hit_melee | 0.4 | 0.6 |  | = hit |
| haste | 0.1 | 0.064 | 0.09 | sim |
| expertise | 0.4 | 2.2 | 0.13 | sim |
| armorpen | 0.1 | 0.075 | 0.00 | sim |
| armor | 0.15 | 0.25 | 0.01 | sim |
| armor_bonus | 0.15 | 0.25 | 0.01 | sim |
| def | 0.7 | 2.5 | 0.09 | sim |
| dodge | 0.6 | 0.57 | 0.08 | sim |
| resilience | 0.2 |  |  | gone: not simulated, not in the recipe |
| health | 0.1 | 0.1 |  | = sta x 0.1 |
| hp5 | 0.3 | 0.088 | 0.03 | sim |
| weapondmg |  | 1.1 | 0.00 | sim |
| dps_melee |  | 3 | 0.00 | sim |

## Druid: Restoration (`druid_resto`)

Not simulated: every number is set by hand.

Set by hand. Healing over time cannot crit, so crit counts least here; Spirit keeps some mana coming in while casting.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| sta | 0.4 | 0.25 |  | hand |
| int | 1 | 1 |  | hand |
| spi | 0.7 | 0.7 |  | hand |
| crit | 0.3 | 0.3 |  | hand |
| haste | 0.4 | 0.4 |  | hand |
| heal | 1 | 1 |  | hand |
| crit_spell | 0.3 | 0.3 |  | = crit |
| mp5 | 2 | 2 |  | hand |
| mana | 0.05 | 0.05 |  | hand |
| armor | 0.01 | 0.005 |  | hand |
| armor_bonus | 0.01 | 0.005 |  | hand |
| health |  | 0.025 |  | hand |
| sp | 1 | 1 |  | = spelldmg + heal |

## Hunter (`hunter`)

Simulated as `hunter/dps`. Builds: MM, BM, SV. Anchor: `agi` = 1.

Left out: SV Weave, SV Melee.

A hunter at range: Marksmanship, Beast Mastery and Survival. Attack power on an item counts at range too.

- In hand: MM: twohand; BM: twohand; SV: twohand.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| str | 0.1 |  | 0.00 | sim: nothing | 0.00 / 0.00 / 0.00 |
| agi | 1 | 1 | 0.01 | sim | 1.00 / 1.00 / 1.00 |
| sta | 0.4 | 0.25 |  | hand |  |
| int | 0.3 | 0.57 | 0.03 | sim | 0.63 / 0.41 / 0.68 |
| spi | 0.2 | 0.091 | 0.03 | sim | 0.10 / 0.04 / 0.13 |
| ap | 0.45 | 0.33 | 0.00 | sim | 0.33 / 0.33 / 0.32 |
| rap | 0.4 | 0.33 | 0.00 | sim | 0.33 / 0.33 / 0.32 |
| crit | 0.7 | 0.89 | 0.02 | sim | 0.96 / 0.96 / 0.75 |
| crit_melee | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| crit_ranged | 0.7 | 0.89 |  | = crit |  |
| hit | 1 | 0.03 | 0.00 | sim | 0.04 / 0.03 / 0.03 |
| hit_melee | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| hit_ranged | 1 | 0.03 |  | = hit |  |
| haste | 0.5 | 0.65 | 0.05 | sim | 0.65 / 0.61 / 0.70 |
| expertise |  | 0.23 | 0.05 | sim | 0.22 / 0.47 / 0.00 |
| armorpen | 0.3 | 0.12 | 0.00 | sim | 0.12 / 0.11 / 0.12 |
| mp5 | 1 | 0.32 | 0.03 | sim | 0.41 / 0.06 / 0.48 |
| mana | 0.02 |  |  | gone: not simulated, not in the recipe |  |
| armor | 0.02 | 0.005 |  | hand |  |
| armor_bonus | 0.02 | 0.005 |  | hand |  |
| def | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| dodge | 0.2 |  |  | gone: not simulated, not in the recipe |  |
| parry | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| health | 0.04 | 0.025 |  | hand |  |
| hp5 | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| dps | 1 |  |  | gone: not simulated, not in the recipe |  |
| weapondmg |  | 0.97 | 0.00 | sim | 1.00 / 0.92 / 0.99 |
| skill_bow | 0.5 |  |  | gone: not simulated, not in the recipe |  |
| dps_twohand |  | 0.13 | 0.00 | sim | 0.00 / 0.40 / 0.00 |
| dps_ranged | 5 | 3.2 | 0.00 | sim | 3.30 / 3.02 / 3.26 |

## Mage (`mage`)

Simulated as `mage/dps`. Builds: Arcane / Arcane, Arcane / Arcane Fire, FFB / FFB, Fire / Fire, Frost / Frost Incin, Frost / Frost Med. Anchor: `spelldmg` = 1.

Arcane, Fire and Frost builds together. Damage of one school counts as it does for the build that uses that school most.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| sta | 0.5 | 0.25 |  | hand |  |
| int | 1 | 0.53 | 0.03 | sim | 0.90 / 0.88 / 0.18 / 0.49 / 0.55 / 0.22 |
| spi | 0.5 | 0.16 | 0.03 | sim | 0.23 / 0.20 / 0.00 / 0.13 / 0.33 / 0.03 |
| crit | 0.7 | 0.75 | 0.03 | sim | 0.66 / 0.67 / 0.95 / 0.84 / 0.70 / 0.70 |
| hit | 0.8 | 1.5 | 0.04 | sim | 1.38 / 1.53 / 1.47 / 1.49 / 1.54 / 1.46 |
| haste | 0.6 | 0.92 | 0.04 | sim | 0.72 / 0.87 / 1.22 / 0.79 / 0.86 / 1.07 |
| spelldmg | 1.2 | 1 | 0.00 | sim | 1.00 / 1.00 / 1.00 / 1.00 / 1.00 / 1.00 |
| sd_arcane | 0.5 | 0.89 |  | sim, the build that uses it most | 0.89 / 0.62 / 0.00 / 0.12 / 0.00 / 0.00 |
| sd_fire | 0.8 | 1 |  | sim, the build that uses it most | 0.11 / 0.38 / 1.00 / 0.88 / 0.00 / 0.00 |
| sd_frost | 0.8 | 1 |  | sim, the build that uses it most | 0.00 / 0.00 / 0.00 / 0.00 / 1.00 / 1.00 |
| crit_spell | 0.7 | 0.75 |  | = crit |  |
| hit_spell | 0.8 | 1.5 |  | = hit |  |
| spellpen | 0.2 | 2.3 | 0.02 | sim | 2.61 / 2.50 / 2.22 / 2.20 / 2.14 / 2.14 |
| mp5 | 1 | 0.25 | 0.03 | sim | 0.26 / 0.27 / -0.13 / 0.17 / 0.86 / 0.05 |
| mana | 0.05 | 0.006 | 0.01 | sim | 0.00 / 0.00 / 0.00 / 0.00 / 0.04 / 0.00 |
| armor | 0.01 | 0.005 |  | hand |  |
| armor_bonus | 0.01 | 0.005 |  | hand |  |
| health |  | 0.025 |  | hand |  |
| dps_ranged | 0.5 |  |  | gone: not simulated, not in the recipe |  |
| sp | 1.2 | 1 |  | = spelldmg + heal |  |

## Paladin: Holy (`paladin_holy`)

Not simulated: every number is set by hand.

Set by hand. A crit heal gives its mana back (Illumination), so crit is worth nearly as much as Intellect; a paladin's Spirit does little.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| sta | 0.4 | 0.25 |  | hand |
| int | 1 | 1 |  | hand |
| spi | 0.2 | 0.2 |  | hand |
| crit | 0.8 | 0.8 |  | hand |
| haste | 0.5 | 0.5 |  | hand |
| heal | 1 | 1 |  | hand |
| crit_spell | 0.8 | 0.8 |  | = crit |
| mp5 | 2 | 2 |  | hand |
| mana | 0.05 | 0.05 |  | hand |
| armor | 0.02 | 0.005 |  | hand |
| armor_bonus | 0.02 | 0.005 |  | hand |
| health |  | 0.025 |  | hand |
| sp | 1 | 1 |  | = spelldmg + heal |

## Paladin: Protection (`paladin_prot`)

Simulated as `paladin/protection`. Builds: Balanced / BiS, Offensive / BiS. Anchor: `sta` = 1.

A one-hander and a shield. A paladin holds threat with Holy damage, which spell damage adds to.

- In hand: Balanced / BiS: single; Offensive / BiS: single.
- Counted: threat 0.5, damage taken 0.5, burst 1; the burst first scaled by 0.36.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| str | 0.3 | 0.11 | 0.00 | sim | 0.12 / 0.11 |
| agi | 0.5 | 0.68 | 0.05 | sim | 0.67 / 0.68 |
| sta | 1 | 1 | 0.01 | sim | 1.00 / 1.00 |
| int | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| ap | 0.1 | 0.046 | 0.00 | sim | 0.05 / 0.04 |
| crit | 0.1 | 0.19 | 0.00 | sim | 0.19 / 0.18 |
| crit_melee | 0.1 | 0.19 |  | = crit |  |
| hit | 0.4 | 0.15 | 0.01 | sim | 0.16 / 0.14 |
| hit_melee | 0.4 | 0.15 |  | = hit |  |
| haste |  | 0.14 | 0.05 | sim | 0.09 / 0.20 |
| expertise | 0.4 | 1.3 | 0.08 | sim | 1.25 / 1.38 |
| armorpen |  | 0.007 | 0.00 | sim | 0.01 / 0.01 |
| spelldmg | 0.5 | 0.24 | 0.00 | sim | 0.25 / 0.23 |
| sd_holy | 0.5 | 0.24 |  | sim, the build that uses it most | 0.24 / 0.24 |
| mp5 | 0.5 |  |  | gone: not simulated, not in the recipe |  |
| mana | 0.02 |  |  | gone: not simulated, not in the recipe |  |
| armor | 0.06 | 0.082 | 0.00 | sim | 0.09 / 0.08 |
| armor_bonus | 0.06 | 0.082 | 0.00 | sim | 0.09 / 0.08 |
| def | 1 | 1.6 | 0.06 | sim | 1.57 / 1.68 |
| dodge | 0.6 | 0.51 | 0.05 | sim | 0.40 / 0.62 |
| parry | 0.5 | 0.43 | 0.04 | sim | 0.33 / 0.53 |
| block | 0.2 | 0.38 | 0.11 | sim | 0.19 / 0.57 |
| blockvalue | 0.3 | 0.24 | 0.00 | sim | 0.27 / 0.21 |
| resilience | 0.2 |  |  | gone: not simulated, not in the recipe |  |
| health | 0.1 | 0.1 |  | = sta x 0.1 |  |
| hp5 | 0.3 | 0.028 | 0.00 | sim | 0.05 / 0.01 |
| dps_onehand | 1 | 0.58 | 0.00 | sim | 0.62 / 0.54 |
| dps_mainhand | 1 | 0.58 | 0.00 | sim | 0.62 / 0.54 |
| sp | 0.5 | 0.24 |  | = spelldmg + heal |  |

## Paladin: Retribution (`paladin_ret`)

Simulated as `paladin/retribution`. Builds: Unsealed Wrath, Holy Shock. Anchor: `str` = 1.

A two-hander. Spell damage adds to seals and judgements. Weapon speed is set by hand: a slow weapon hits harder with each seal.

- In hand: Unsealed Wrath: twohand; Holy Shock: twohand.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| str | 1 | 1 | 0.00 | sim | 1.00 / 1.00 |
| agi | 0.5 | 0.79 | 0.03 | sim | 0.80 / 0.78 |
| sta | 0.5 | 0.25 |  | hand |  |
| int | 0.3 | 0.68 | 0.01 | sim | 0.61 / 0.75 |
| spi | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| ap | 0.5 | 0.42 | 0.00 | sim | 0.42 / 0.42 |
| crit | 1 | 1.2 | 0.03 | sim | 1.12 / 1.24 |
| crit_melee | 1 | 1.2 |  | = crit |  |
| hit | 1 | 0.53 | 0.03 | sim | 0.33 / 0.73 |
| hit_melee | 1 | 0.53 |  | = hit |  |
| haste | 0.6 | 1.2 | 0.03 | sim | 1.05 / 1.33 |
| expertise | 0.8 | 2.1 | 0.03 | sim | 2.25 / 1.99 |
| armorpen | 0.3 | 0.092 | 0.00 | sim | 0.09 / 0.09 |
| spelldmg | 0.3 | 0.92 | 0.00 | sim | 0.81 / 1.03 |
| sd_holy | 0.3 | 0.77 |  | sim, the build that uses it most | 0.75 / 0.77 |
| crit_spell | 0.2 |  |  | gone: not simulated, not in the recipe |  |
| spellpen |  | 0.3 | 0.01 | sim | 0.27 / 0.33 |
| mp5 | 0.6 |  | 0.01 | sim: nothing | 0.00 / 0.00 |
| mana | 0.02 |  |  | gone: not simulated, not in the recipe |  |
| armor | 0.02 | 0.005 |  | hand |  |
| armor_bonus | 0.02 | 0.005 |  | hand |  |
| def | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| dodge | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| parry | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| block | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| blockvalue | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| health | 0.05 | 0.025 |  | hand |  |
| hp5 | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| dps_twohand | 7 | 5.9 | 0.02 | sim | 5.89 / 5.82 |
| speed_twohand | 8 | 8 |  | hand |  |
| dps_onehand | 5 |  |  | gone: not simulated, not in the recipe |  |
| dps_mainhand | 5 |  |  | gone: not simulated, not in the recipe |  |
| sp | 0.3 | 0.92 |  | = spelldmg + heal |  |

## Priest: DPS (`priest_dps`)

Simulated as `priest/dps`. Builds: Shadow. Anchor: `spelldmg` = 1.

Shadow. Mana lasts the simulated fight, so Spirit and mana every 5 seconds count for nothing.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| sta | 0.5 | 0.25 |  | hand |
| int | 1 | 0.26 | 0.02 | sim |
| spi | 0.8 |  | 0.03 | sim: nothing |
| crit | 0.4 | 0.94 | 0.04 | sim |
| hit | 0.7 | 1.2 | 0.10 | sim |
| haste | 0.5 |  | 0.08 | sim: nothing |
| spelldmg | 1.2 | 1 | 0.00 | sim |
| sd_holy | 0.4 |  |  | sim: nothing |
| sd_shadow | 1 | 1 |  | sim |
| crit_spell | 0.4 | 0.94 |  | = crit |
| hit_spell | 0.7 | 1.2 |  | = hit |
| spellpen | 0.2 | 2.5 | 0.03 | sim |
| mp5 | 1 |  | 0.04 | sim: nothing |
| mana | 0.05 |  | 0.00 | sim: nothing |
| armor | 0.01 | 0.005 |  | hand |
| armor_bonus | 0.01 | 0.005 |  | hand |
| health |  | 0.025 |  | hand |
| dps_ranged | 0.5 |  |  | gone: not simulated, not in the recipe |
| sp | 1.2 | 1 |  | = spelldmg + heal |

## Priest: Healer (`priest_healer`)

Not simulated: every number is set by hand.

Set by hand. Spirit keeps mana coming in while casting (Meditation) and adds to healing (Spiritual Guidance).

| Stat | now | new | ± | from |
|---|---|---|---|---|
| sta | 0.4 | 0.25 |  | hand |
| int | 1 | 1 |  | hand |
| spi | 0.9 | 0.9 |  | hand |
| crit | 0.4 | 0.4 |  | hand |
| haste | 0.5 | 0.5 |  | hand |
| heal | 1 | 1 |  | hand |
| crit_spell | 0.4 | 0.4 |  | = crit |
| mp5 | 2 | 2 |  | hand |
| mana | 0.05 | 0.05 |  | hand |
| armor | 0.01 | 0.005 |  | hand |
| armor_bonus | 0.01 | 0.005 |  | hand |
| health |  | 0.025 |  | hand |
| sp | 1 | 1 |  | = spelldmg + heal |

## Rogue (`rogue`)

Simulated as `rogue/dps`. Builds: Asn Muti, Combat Venom, Combat SS, Combat BS, Subtlety Death Mark, Hemo Seal Fate. Anchor: `agi` = 1.

Dagger and sword builds together. Weapon speed is set by hand: most attacks use the main hand's weapon, and a slow one hits harder.

- In hand: Asn Muti: pair; Combat Venom: pair; Combat SS: pair; Combat BS: pair; Subtlety Death Mark: pair; Hemo Seal Fate: pair.
- sta: the recipe's 0.25 replaces the simulated 0.00.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| str | 0.55 | 0.59 | 0.00 | sim | 0.58 / 0.59 / 0.58 / 0.59 / 0.58 / 0.60 |
| agi | 1 | 1 | 0.01 | sim | 1.00 / 1.00 / 1.00 / 1.00 / 1.00 / 1.00 |
| sta | 0.4 | 0.25 |  | hand |  |
| ap | 0.55 | 0.53 | 0.00 | sim | 0.52 / 0.54 / 0.53 / 0.53 / 0.53 / 0.55 |
| crit | 0.9 | 0.89 | 0.01 | sim | 0.97 / 0.88 / 0.86 / 0.83 / 0.86 / 0.91 |
| crit_melee | 0.9 | 0.89 |  | = crit |  |
| hit | 1.2 | 0.92 | 0.02 | sim | 1.01 / 0.98 / 0.93 / 0.98 / 0.82 / 0.80 |
| hit_melee | 1.2 | 0.92 |  | = hit |  |
| haste | 0.7 | 0.68 | 0.02 | sim | 0.73 / 0.72 / 0.71 / 0.84 / 0.52 / 0.53 |
| expertise | 1 | 1.2 | 0.02 | sim | 1.36 / 1.12 / 1.16 / 1.23 / 1.04 / 1.16 |
| armorpen | 0.4 | 0.18 | 0.00 | sim | 0.22 / 0.19 / 0.20 / 0.21 / 0.13 / 0.15 |
| spellpen |  | 0.24 | 0.00 | sim | 0.37 / 0.30 / 0.16 / 0.18 / 0.13 / 0.28 |
| armor | 0.02 | 0.005 |  | hand |  |
| armor_bonus | 0.02 | 0.005 |  | hand |  |
| def | 0.2 |  |  | gone: not simulated, not in the recipe |  |
| dodge | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| parry | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| health | 0.05 | 0.025 |  | hand |  |
| hp5 | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| weapondmg |  | 4.3 | 0.00 | sim | 5.06 / 4.31 / 4.35 / 5.99 / 2.90 / 2.98 |
| dps_onehand | 8 | 4.6 | 0.01 | sim | 3.85 / 4.85 / 5.04 / 4.38 / 4.69 / 5.00 |
| speed_onehand | 4 | 4 |  | hand |  |
| dps_mainhand | 8 | 4.6 | 0.01 | sim | 3.85 / 4.85 / 5.04 / 4.38 / 4.69 / 5.00 |
| speed_mainhand | 4 | 4 |  | hand |  |
| dps_offhand | 4 | 1.5 | 0.00 | sim | 1.47 / 1.82 / 1.79 / 2.09 / 0.92 / 0.83 |

## Shaman: Elemental (`shaman_ele`)

Simulated as `shaman/elemental`. Builds: Default. Anchor: `spelldmg` = 1.

Lightning is Nature damage; the shocks and totems use Fire a little.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| sta | 0.5 | 0.25 |  | hand |
| int | 1 | 0.23 | 0.04 | sim |
| spi | 0.3 |  | 0.04 | sim: nothing |
| crit | 0.8 | 0.8 | 0.04 | sim |
| hit | 0.8 | 1.6 | 0.10 | sim |
| haste | 0.6 | 0.97 | 0.10 | sim |
| spelldmg | 1.2 | 1 | 0.00 | sim |
| sd_fire | 0.3 | 0.12 |  | sim |
| sd_frost | 0.3 |  |  | gone: not simulated, not in the recipe |
| sd_nature | 1 | 0.88 |  | sim |
| crit_spell | 0.8 | 0.8 |  | = crit |
| hit_spell | 0.8 | 1.6 |  | = hit |
| spellpen | 0.2 | 2.3 | 0.04 | sim |
| mp5 | 1.2 |  | 0.05 | sim: nothing |
| mana | 0.05 |  |  | gone: not simulated, not in the recipe |
| armor | 0.02 | 0.005 |  | hand |
| armor_bonus | 0.02 | 0.005 |  | hand |
| health |  | 0.025 |  | hand |
| sp | 1.2 | 1 |  | = spelldmg + heal |

## Shaman: Enhancement (`shaman_enh`)

Simulated as `shaman/enhancement`. Builds: Default. Anchor: `str` = 1.

A two-hander. Spell damage adds to shocks and weapon enchants, and Intellect keeps them going. Weapon speed is set by hand: Windfury and Stormstrike hit hardest with a slow weapon.

- In hand: Default: twohand.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| str | 1 | 1 | 0.00 | sim |
| agi | 0.6 | 0.69 | 0.05 | sim |
| sta | 0.5 | 0.25 |  | hand |
| int | 0.4 | 1 | 0.04 | sim |
| spi | 0.1 |  | 0.04 | sim: nothing |
| ap | 0.5 | 0.45 | 0.00 | sim |
| crit | 1 | 1.4 | 0.04 | sim |
| crit_melee | 1 | 1.4 |  | = crit |
| hit | 1 |  | 0.00 | sim: nothing |
| hit_melee | 1 |  |  | gone: not simulated, not in the recipe |
| haste | 0.6 | 1.6 | 0.05 | sim |
| expertise | 0.8 | 2.3 | 0.05 | sim |
| armorpen | 0.3 | 0.16 | 0.00 | sim |
| spelldmg | 0.3 | 0.88 | 0.00 | sim |
| sd_fire | 0.1 | 0.34 |  | sim |
| sd_frost | 0.1 |  |  | gone: not simulated, not in the recipe |
| sd_nature | 0.2 | 0.45 |  | sim |
| crit_spell | 0.3 |  |  | gone: not simulated, not in the recipe |
| hit_spell | 0.2 |  |  | gone: not simulated, not in the recipe |
| spellpen |  | 2 | 0.04 | sim |
| mp5 | 0.8 |  |  | gone: not simulated, not in the recipe |
| mana | 0.02 |  |  | gone: not simulated, not in the recipe |
| armor | 0.02 | 0.005 |  | hand |
| armor_bonus | 0.02 | 0.005 |  | hand |
| def | 0.3 |  |  | gone: not simulated, not in the recipe |
| dodge | 0.3 |  |  | gone: not simulated, not in the recipe |
| parry | 0.2 |  |  | gone: not simulated, not in the recipe |
| block | 0.1 |  |  | gone: not simulated, not in the recipe |
| blockvalue | 0.1 |  |  | gone: not simulated, not in the recipe |
| health | 0.05 | 0.025 |  | hand |
| hp5 | 0.3 |  |  | gone: not simulated, not in the recipe |
| dps_twohand | 7 | 6.4 | 0.03 | sim |
| speed_twohand | 8 | 8 |  | hand |
| dps_onehand | 6 |  |  | gone: not simulated, not in the recipe |
| speed_onehand | 4 |  |  | gone: not simulated, not in the recipe |
| dps_mainhand | 6 |  |  | gone: not simulated, not in the recipe |
| speed_mainhand | 4 |  |  | gone: not simulated, not in the recipe |
| dps_offhand | 3 |  |  | gone: not simulated, not in the recipe |
| sp | 0.3 | 0.88 |  | = spelldmg + heal |

## Shaman: Restoration (`shaman_resto`)

Not simulated: every number is set by hand.

Set by hand. A shaman's Spirit gives little mana while casting, so mana every 5 seconds and Intellect carry it.

| Stat | now | new | ± | from |
|---|---|---|---|---|
| sta | 0.4 | 0.25 |  | hand |
| int | 1 | 1 |  | hand |
| spi | 0.3 | 0.3 |  | hand |
| crit | 0.5 | 0.5 |  | hand |
| haste | 0.5 | 0.5 |  | hand |
| heal | 1 | 1 |  | hand |
| crit_spell | 0.5 | 0.5 |  | = crit |
| mp5 | 2 | 2 |  | hand |
| mana | 0.05 | 0.05 |  | hand |
| armor | 0.02 | 0.005 |  | hand |
| armor_bonus | 0.02 | 0.005 |  | hand |
| health |  | 0.025 |  | hand |
| sp | 1 | 1 |  | = spelldmg + heal |

## Warlock (`warlock`)

Simulated as `warlock/dps`. Builds: Demo (Fire Brand), Demo (Shadow Brand), Destro, SM/Ruin, Aff (Wrack). Anchor: `spelldmg` = 1.

Shadow and Fire builds together. Damage of one school counts as it does for the build that uses that school most.

- sta: the recipe's 0.25 replaces the simulated 0.00.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| sta | 0.8 | 0.25 |  | hand |  |
| int | 1 | 0.32 | 0.04 | sim | 0.32 / 0.41 / 0.28 / 0.28 / 0.31 |
| spi | 0.2 | 0.063 | 0.04 | sim | 0.00 / 0.16 / 0.00 / 0.13 / 0.03 |
| crit | 0.5 | 0.72 | 0.02 | sim | 0.61 / 0.72 / 0.72 / 0.75 / 0.80 |
| hit | 0.8 | 1 | 0.04 | sim | 1.23 / 1.39 / 1.01 / 0.89 / 0.66 |
| haste | 0.5 | 0.65 | 0.04 | sim | 0.72 / 0.75 / 0.72 / 0.69 / 0.36 |
| spelldmg | 1.2 | 1 | 0.00 | sim | 1.00 / 1.00 / 1.00 / 1.00 / 1.00 |
| sd_fire | 0.5 | 0.74 |  | sim, the build that uses it most | 0.74 / 0.09 / 0.65 / 0.09 / 0.00 |
| sd_shadow | 1 | 1 |  | sim, the build that uses it most | 0.26 / 0.91 / 0.35 / 0.91 / 1.00 |
| crit_spell | 0.5 | 0.72 |  | = crit |  |
| hit_spell | 0.8 | 1 |  | = hit |  |
| spellpen | 0.2 | 1.1 | 0.01 | sim | 1.32 / 1.35 / 1.39 / 1.19 / 0.17 |
| mp5 | 0.5 | 0.31 | 0.04 | sim | 0.32 / 0.34 / 0.33 / 0.29 / 0.28 |
| mana | 0.05 |  |  | gone: not simulated, not in the recipe |  |
| armor | 0.01 | 0.005 |  | hand |  |
| armor_bonus | 0.01 | 0.005 |  | hand |  |
| health | 0.06 | 0.025 |  | hand |  |
| hp5 | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| dps_ranged | 0.5 |  |  | gone: not simulated, not in the recipe |  |
| sp | 1.2 | 1 |  | = spelldmg + heal |  |

## Warrior: DPS (`warrior_dps`)

Simulated as `warrior/dps`. Builds: Fury / Pre-BiS, Fury 2H / Pre-BiS, Arms / Pre-BiS. Anchor: `str` = 1.

Fury with a pair of weapons, Fury and Arms with a two-hander. Weapon speed is set by hand: a slow weapon hits harder with instant attacks.

- In hand: Fury / Pre-BiS: pair; Fury 2H / Pre-BiS: twohand; Arms / Pre-BiS: twohand.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| str | 1 | 1 | 0.00 | sim | 1.00 / 1.00 / 1.00 |
| agi | 0.6 | 0.88 | 0.05 | sim | 0.84 / 0.91 / 0.88 |
| sta | 0.5 | 0.25 |  | hand |  |
| ap | 0.5 | 0.45 | 0.00 | sim | 0.45 / 0.45 / 0.45 |
| crit | 1 | 1.1 | 0.05 | sim | 1.04 / 1.17 / 1.12 |
| crit_melee | 1 | 1.1 |  | = crit |  |
| hit | 1.2 | 0.29 | 0.03 | sim | 0.77 / 0.04 / 0.05 |
| hit_melee | 1.2 | 0.29 |  | = hit |  |
| haste | 0.7 | 0.81 | 0.06 | sim | 0.83 / 0.90 / 0.71 |
| expertise | 1 | 0.96 | 0.06 | sim | 0.99 / 1.09 / 0.79 |
| armorpen | 0.4 | 0.21 | 0.00 | sim | 0.19 / 0.21 / 0.21 |
| armor | 0.02 | 0.005 |  | hand |  |
| armor_bonus | 0.02 | 0.005 |  | hand |  |
| def | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| dodge | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| parry | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| block | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| blockvalue | 0.1 |  |  | gone: not simulated, not in the recipe |  |
| health | 0.05 | 0.025 |  | hand |  |
| hp5 | 0.3 |  |  | gone: not simulated, not in the recipe |  |
| dps_twohand | 7 | 6.9 | 0.02 | sim, the 2 of 3 builds holding one | - / 6.27 / 7.56 |
| speed_twohand | 8 | 8 |  | hand |  |
| dps_onehand | 7 | 4.8 | 0.02 | sim, the 1 of 3 builds holding one | 4.77 / - / - |
| speed_onehand | 4 | 4 |  | hand |  |
| dps_mainhand | 7 | 4.8 | 0.02 | sim, the 1 of 3 builds holding one | 4.77 / - / - |
| speed_mainhand | 4 | 4 |  | hand |  |
| dps_offhand | 3.5 | 1.6 | 0.01 | sim, the 1 of 3 builds holding one | 1.59 / - / - |

## Warrior: Protection (`warrior_prot`)

Simulated as `warrior/protection`. Builds: Offensive / Pre-BiS, Balanced / Pre-BiS. Anchor: `sta` = 1.

A one-hander and a shield. Shield Block is up for most of a fight, so block rating adds nothing; block value takes damage off every blocked hit and adds to Shield Slam.

- In hand: Offensive / Pre-BiS: single; Balanced / Pre-BiS: single.
- Counted: threat 0.5, damage taken 0.5, burst 1; the burst first scaled by 0.36.

| Stat | now | new | ± | from | each build |
|---|---|---|---|---|---|
| str | 0.3 | 0.32 | 0.01 | sim | 0.28 / 0.36 |
| agi | 0.5 | 0.94 | 0.05 | sim | 0.80 / 1.09 |
| sta | 1 | 1 | 0.04 | sim | 1.00 / 1.00 |
| ap | 0.15 | 0.14 | 0.00 | sim | 0.12 / 0.15 |
| crit | 0.2 | 0.22 | 0.01 | sim | 0.19 / 0.24 |
| crit_melee | 0.2 | 0.22 |  | = crit |  |
| hit | 0.5 | 0.032 | 0.03 | sim | 0.04 / 0.02 |
| hit_melee | 0.5 | 0.032 |  | = hit |  |
| haste | 0.1 | 0.029 | 0.08 | sim | 0.13 / -0.07 |
| expertise | 0.5 | 2.4 | 0.11 | sim | 2.74 / 2.05 |
| armorpen | 0.1 | 0.058 | 0.00 | sim | 0.05 / 0.06 |
| armor | 0.06 | 0.11 | 0.00 | sim | 0.10 / 0.12 |
| armor_bonus | 0.06 | 0.11 | 0.00 | sim | 0.10 / 0.12 |
| def | 1 | 1.3 | 0.06 | sim | 1.24 / 1.45 |
| dodge | 0.6 | 0.82 | 0.05 | sim | 0.73 / 0.90 |
| parry | 0.5 | 0.64 | 0.04 | sim | 0.57 / 0.70 |
| block | 0.2 |  | 0.06 | sim: nothing | 0.00 / 0.00 |
| blockvalue | 0.4 | 0.51 | 0.03 | sim | 0.44 / 0.58 |
| resilience | 0.2 |  |  | gone: not simulated, not in the recipe |  |
| health | 0.1 | 0.1 |  | = sta x 0.1 |  |
| hp5 | 0.3 | 0.024 | 0.02 | sim | 0.00 / 0.05 |
| dps_onehand | 1.5 | 0.74 | 0.00 | sim | 0.66 / 0.82 |
| dps_mainhand | 1.5 | 0.74 | 0.00 | sim | 0.66 / 0.82 |
