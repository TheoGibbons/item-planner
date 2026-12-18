<?php

declare(strict_types=1);

namespace ItemPlanner\Builder;

/**
 * Canonical stat names, shared with the addon (Addon/ItemPlanner/Core/Stats.lua uses the same keys).
 *
 * Two inputs are mapped onto them: the keys `C_Item.GetItemStats` returns in game, and the numeric
 * stat codes used by the client tables (ItemBonus, ItemSparse).
 */
final class Stats
{
    /** GetItemStats key => canonical stat. A key not listed here stops the build. */
    public const GAME_KEYS = [
        'ITEM_MOD_STRENGTH_SHORT' => 'str',
        'ITEM_MOD_AGILITY_SHORT' => 'agi',
        'ITEM_MOD_STAMINA_SHORT' => 'sta',
        'ITEM_MOD_INTELLECT_SHORT' => 'int',
        'ITEM_MOD_SPIRIT_SHORT' => 'spi',
        'RESISTANCE0_NAME' => 'armor',
        'ITEM_MOD_EXTRA_ARMOR_SHORT' => 'armor_bonus',
        'ITEM_MOD_ATTACK_POWER_SHORT' => 'ap',
        'ITEM_MOD_RANGED_ATTACK_POWER_SHORT' => 'rap',
        'ITEM_MOD_FERAL_ATTACK_POWER_SHORT' => 'feral_ap',
        'ITEM_MOD_SPELL_POWER_SHORT' => 'sp',
        'ITEM_MOD_SPELL_DAMAGE_DONE_SHORT' => 'spelldmg',
        'ITEM_MOD_SPELL_HEALING_DONE_SHORT' => 'heal',
        'ITEM_MOD_CRIT_RATING_SHORT' => 'crit',
        'ITEM_MOD_CRIT_MELEE_RATING_SHORT' => 'crit_melee',
        'ITEM_MOD_CRIT_RANGED_RATING_SHORT' => 'crit_ranged',
        'ITEM_MOD_CRIT_SPELL_RATING_SHORT' => 'crit_spell',
        'ITEM_MOD_HIT_RATING_SHORT' => 'hit',
        'ITEM_MOD_HIT_MELEE_RATING_SHORT' => 'hit_melee',
        'ITEM_MOD_HIT_RANGED_RATING_SHORT' => 'hit_ranged',
        'ITEM_MOD_HIT_SPELL_RATING_SHORT' => 'hit_spell',
        'ITEM_MOD_DEFENSE_SKILL_RATING_SHORT' => 'def',
        'ITEM_MOD_DODGE_RATING_SHORT' => 'dodge',
        'ITEM_MOD_PARRY_RATING_SHORT' => 'parry',
        'ITEM_MOD_BLOCK_RATING_SHORT' => 'block',
        'ITEM_MOD_BLOCK_VALUE_SHORT' => 'blockvalue',
        'ITEM_MOD_HASTE_RATING_SHORT' => 'haste',
        'ITEM_MOD_EXPERTISE_RATING_SHORT' => 'expertise',
        'ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT' => 'armorpen',
        'ITEM_MOD_SPELL_PENETRATION_SHORT' => 'spellpen',
        'ITEM_MOD_RESILIENCE_RATING_SHORT' => 'resilience',
        'ITEM_MOD_MANA_REGENERATION_SHORT' => 'mp5',
        'ITEM_MOD_HEALTH_REGEN_SHORT' => 'hp5',
        'ITEM_MOD_HEALTH_REGENERATION_SHORT' => 'hp5',
        'ITEM_MOD_MANA_SHORT' => 'mana',
        'ITEM_MOD_HEALTH_SHORT' => 'health',
        'ITEM_MOD_DAMAGE_PER_SECOND_SHORT' => 'dps',
        // The game reports a school resistance twice, under RESISTANCEn_NAME and ITEM_MOD_<school>_RESISTANCE_SHORT,
        // with the same value. fromGame keeps one.
        'RESISTANCE1_NAME' => 'res_holy',
        'RESISTANCE2_NAME' => 'res_fire',
        'RESISTANCE3_NAME' => 'res_nature',
        'RESISTANCE4_NAME' => 'res_frost',
        'RESISTANCE5_NAME' => 'res_shadow',
        'RESISTANCE6_NAME' => 'res_arcane',
        'ITEM_MOD_HOLY_RESISTANCE_SHORT' => 'res_holy',
        'ITEM_MOD_FIRE_RESISTANCE_SHORT' => 'res_fire',
        'ITEM_MOD_NATURE_RESISTANCE_SHORT' => 'res_nature',
        'ITEM_MOD_FROST_RESISTANCE_SHORT' => 'res_frost',
        'ITEM_MOD_SHADOW_RESISTANCE_SHORT' => 'res_shadow',
        'ITEM_MOD_ARCANE_RESISTANCE_SHORT' => 'res_arcane',
        'ITEM_MOD_SPELL_RESISTANCE_ALL_SCHOOLS_SHORT' => 'res_all',
        // "Increases damage done by Fire spells and effects by up to N."
        'ITEM_MOD_HOLY_DAMAGE_DONE_SHORT' => 'sd_holy',
        'ITEM_MOD_FIRE_DAMAGE_DONE_SHORT' => 'sd_fire',
        'ITEM_MOD_NATURE_DAMAGE_DONE_SHORT' => 'sd_nature',
        'ITEM_MOD_FROST_DAMAGE_DONE_SHORT' => 'sd_frost',
        'ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT' => 'sd_shadow',
        'ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT' => 'sd_arcane',
        // "+1 Weapon Damage."
        'ITEM_MOD_PHYSICAL_DAMAGE_DONE_SHORT' => 'weapondmg',
        // "+N Attack Power against Undead." and the like
        'ITEM_MOD_ATTACK_POWER_VS_BEAST_SHORT' => 'ap_beast',
        'ITEM_MOD_ATTACK_POWER_VS_DEMON_SHORT' => 'ap_demon',
        'ITEM_MOD_ATTACK_POWER_VS_DRAGONKIN_SHORT' => 'ap_dragonkin',
        'ITEM_MOD_ATTACK_POWER_VS_ELEMENTAL_SHORT' => 'ap_elemental',
        'ITEM_MOD_ATTACK_POWER_VS_HUMANOID_SHORT' => 'ap_humanoid',
        'ITEM_MOD_ATTACK_POWER_VS_UNDEAD_SHORT' => 'ap_undead',
        'ITEM_MOD_ATTACK_POWER_VS_MECHANICAL_SHORT' => 'ap_mechanical',
        // First seen on build 71427: Strataspike (278614)
        'ITEM_MOD_ATTACK_POWER_VS_GIANT_SHORT' => 'ap_giant',
        // "Increases damage done to Undead by magical spells and effects by up to N."
        'ITEM_MOD_SPELL_DAMAGE_VS_BEAST_SHORT' => 'sd_beast',
        'ITEM_MOD_SPELL_DAMAGE_VS_DEMON_SHORT' => 'sd_demon',
        'ITEM_MOD_SPELL_DAMAGE_VS_DRAGONKIN_SHORT' => 'sd_dragonkin',
        'ITEM_MOD_SPELL_DAMAGE_VS_ELEMENTAL_SHORT' => 'sd_elemental',
        'ITEM_MOD_SPELL_DAMAGE_VS_HUMANOID_SHORT' => 'sd_humanoid',
        'ITEM_MOD_SPELL_DAMAGE_VS_UNDEAD_SHORT' => 'sd_undead',
        // "Increased Axes +1." (TooltipParser::SKILLS has the tooltip names)
        'ITEM_MOD_AXES_SHORT' => 'skill_axe',
        'ITEM_MOD_BOWS_SHORT' => 'skill_bow',
        'ITEM_MOD_DAGGERS_SHORT' => 'skill_dagger',
        'ITEM_MOD_FIST_WEAPONS_SHORT' => 'skill_fist',
        // One-handed maces. First seen on build 71427: Beastbreaker (278222)
        'ITEM_MOD_MACES_SHORT' => 'skill_mace',
        'ITEM_MOD_POLEARMS_SHORT' => 'skill_polearm',
        'ITEM_MOD_SWORDS_SHORT' => 'skill_sword',
        'ITEM_MOD_TWOHANDED_AXES_SHORT' => 'skill_2h_axe',
        'ITEM_MOD_TWOHANDED_MACES_SHORT' => 'skill_2h_mace',
        'ITEM_MOD_TWOHANDED_SWORDS_SHORT' => 'skill_2h_sword',
        // "Increased Fishing +15.", "Decreased Cooking -1."
        'ITEM_MOD_COOKING_SHORT' => 'skill_cooking',
        'ITEM_MOD_FISHING_SHORT' => 'skill_fishing',
        'ITEM_MOD_HERBALISM_SHORT' => 'skill_herbalism',
        'ITEM_MOD_MINING_SHORT' => 'skill_mining',
        'ITEM_MOD_SKINNING_SHORT' => 'skill_skinning',
        // "+420 Attack Power in Cat, Bear, and Dire Bear forms only." (Atiesh). The tooltip line only showed
        // once the spell text had loaded, which is why the slice harvest did not have it.
        'ITEM_MOD_MELEE_ATTACK_POWER_SHORT' => 'feral_ap',
        // Mana per 5 seconds ("Mana Per 5 Sec." in the game's strings; AtlasLoot and RXPGuides read it so).
        // Seen on four reputation trinkets whose tooltips were read before the line loaded.
        'ITEM_MOD_POWER_REGEN0_SHORT' => 'mp5',
    ];

    /**
     * GetItemStats keys the builder knows and leaves out: the game reports them and what they do in play is
     * unknown. Empty for now; check an item's tooltip before adding one (README, step 8).
     *
     * @var list<string>
     */
    public const IGNORED_GAME_KEYS = [];

    /**
     * Tooltip percent lines ("Improves your chance to hit by 1.6%.") and the ratings GetItemStats reports for
     * the same effect. When the item has one of the ratings, the line is already scored.
     */
    public const PERCENT_COVERED_BY = [
        'hit_pct' => ['hit', 'hit_melee', 'hit_ranged'],
        'crit_pct' => ['crit', 'crit_melee', 'crit_ranged'],
        'spellhit_pct' => ['hit_spell', 'hit'],
        'spellcrit_pct' => ['crit_spell', 'crit'],
        'dodge_pct' => ['dodge'],
        'parry_pct' => ['parry'],
        'block_pct' => ['block'],
        'expertise_pct' => ['expertise'],
        'haste_pct' => ['haste'],
    ];

    /** Client stat code (ItemBonus Value_0, ItemSparse StatModifier_bonusStat) => canonical stat. */
    public const CODES = [
        0 => 'mana',
        1 => 'health',
        3 => 'agi',
        4 => 'str',
        5 => 'int',
        6 => 'spi',
        7 => 'sta',
        12 => 'def',
        13 => 'dodge',
        14 => 'parry',
        15 => 'block',
        16 => 'hit_melee',
        17 => 'hit_ranged',
        18 => 'hit_spell',
        19 => 'crit_melee',
        20 => 'crit_ranged',
        21 => 'crit_spell',
        31 => 'hit',
        32 => 'crit',
        35 => 'resilience',
        36 => 'haste',
        37 => 'expertise',
        38 => 'ap',
        39 => 'rap',
        40 => 'feral_ap',
        41 => 'heal',
        42 => 'spelldmg',
        43 => 'mp5',
        44 => 'armorpen',
        45 => 'sp',
        46 => 'hp5',
        47 => 'spellpen',
        48 => 'blockvalue',
        50 => 'armor_bonus',
        51 => 'res_fire',
        52 => 'res_frost',
        53 => 'res_holy',
        54 => 'res_shadow',
        55 => 'res_nature',
        56 => 'res_arcane',
        84 => 'sd_holy',
        85 => 'sd_fire',
        86 => 'sd_nature',
        87 => 'sd_frost',
        88 => 'sd_shadow',
        89 => 'sd_arcane',
    ];

    /**
     * How much of a shield's blockvalue is the shield's own block ("40 Block" in the tooltip). Not a stat to
     * weigh: blockvalue already has it. It is kept because the game's stat list reports only the rest.
     */
    public const SHIELD_BLOCK = 'shieldblock';

    /** Canonical stats that come from tooltip text only and are not scored yet (percent values). */
    public const UNSCORED = ['crit_pct', 'hit_pct', 'spellcrit_pct', 'spellhit_pct', 'dodge_pct', 'parry_pct', 'block_pct',
        'expertise_pct', 'haste_pct'];

    /**
     * "Damage and healing +7" (sp) on an item that also has healing or spell damage is shown by the game folded
     * into both: Runed Ring (+7 sp) of Healing (+26 healing, +9 damage) reads "healing +33 and damage +16".
     * Both forms are the same item; this returns the game's form.
     *
     * @param array<string, int|float> $stats
     * @return array<string, int|float>
     */
    public static function foldSpellPower(array $stats): array
    {
        $sp = $stats['sp'] ?? 0;
        if ($sp == 0 || (!isset($stats['heal']) && !isset($stats['spelldmg']))) {
            return $stats;
        }
        $stats['heal'] = ($stats['heal'] ?? 0) + $sp;
        $stats['spelldmg'] = ($stats['spelldmg'] ?? 0) + $sp;
        unset($stats['sp']);
        ksort($stats);
        return $stats;
    }

    public static function fromCode(int $code): string
    {
        return self::CODES[$code] ?? "code_$code";
    }

    /**
     * Maps a GetItemStats table to canonical stats. When two game keys name the same stat (a resistance is
     * reported twice), the larger value is kept: they are one stat, not two to add.
     *
     * @param array<string, int|float> $gameStats
     * @param list<string> $unknown receives keys with no mapping
     * @return array<string, int|float>
     */
    public static function fromGame(array $gameStats, array &$unknown): array
    {
        $out = [];
        foreach ($gameStats as $key => $value) {
            if (!is_int($value) && !is_float($value)) {
                continue;
            }
            $canonical = self::GAME_KEYS[$key] ?? null;
            if ($canonical === null) {
                if (!in_array($key, self::IGNORED_GAME_KEYS, true)) {
                    $unknown[] = (string) $key;
                }
                continue;
            }
            $out[$canonical] = isset($out[$canonical]) ? max($out[$canonical], $value) : $value;
        }
        ksort($out);
        return $out;
    }
}
