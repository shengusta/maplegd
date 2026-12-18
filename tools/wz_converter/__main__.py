"""Command-line entry point: converts client WZ data into Godot resources for the src project.

Example::

    python -m wz_converter --client "C:/MapleStory/v12" \
        --physics-client "C:/MapleStory/v83" \
        --maps 104040000 --avatar default
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

from .exporters.character import (character_image_path, export_afterimage, export_avatar_layers, export_avatar_part,
                                  export_cash_weapon_links, export_hit_effects)
from .exporters.common import ExportContext
from .exporters.effect import (export_basic_effects, export_damage_numbers, export_effect_image,
                               export_item_effects, export_map_effects, export_pet_effects)
from .exporters.pet import export_pet, export_pet_behavior, export_pet_equip, pet_equip_ids, pet_ids
from .exporters.cash_shop import export_cash_shop, sold_item_ids
from .exporters.item import equip_category, export_bullet, export_equip_item, export_item
from .exporters.skill import book_skill_ids, export_skill, export_skill_book
from .exporters.life import export_mob, export_mob_skill, export_morph, export_npc, mob_skill_levels, \
    mob_skill_summons
from .exporters.map import (MapReferences, map_image_path, export_background_set, export_map, export_object_set,
                            export_field_generator, export_portal_sprites, export_tile_set)
from .exporters.login import (LOGIN_STAGE_ID, LOGIN_STAGE_IMAGE, LOGIN_STAGE_OUTPUT, MAKE_CHAR_INFO_IMAGE,
                              export_creation_rules)
from .exporters.physics import PHYSICS_IMAGE, export_physics
from .exporters.quest import export_quests
from .exporters.sound import export_sound, sound_names
from .exporters.ui import chat_balloon_styles, export_chat_balloon
from .exporters.ui_layout import (export_area_codes, export_map_clock, export_map_helper, export_reactor,
                                  export_ui_layout, export_world_maps)
from .exporters.fonts import export_ui_font
from .index import build_index
from .wz import WzFileSystem

# The Cash Shop preview pane's small field (a map image in UI.wz, like the login stage).
CASH_SHOP_PREVIEW_IMAGE = "UI/CashShopPreview.img"
CASH_SHOP_PREVIEW_OUTPUT = "map/cash_shop_preview.tres"

DEFAULT_PROJECT = Path(__file__).resolve().parents[2] / "src"

# Beginner look: body, head, face, hair, coat (White Undershirt), pants (Blue Jean Shorts), shoes (Red Rubber Boots).
DEFAULT_AVATAR = [("", 2000), ("", 12000), ("Face", 20000), ("Hair", 30000),
                  ("Coat", 1040002), ("Pants", 1060002), ("Shoes", 1072001)]


def _log(message: str) -> None:
    print(message, flush=True)


# The UI text fonts converted with --ui: (face, size, bold, quality, name suffix). A None quality takes
# --balloon-font-quality (aliased for Classic World); the tooltip titles (Arial 14 bold) and the item tooltips'
# stat values (Arial 12 bold, "_aa") are antialiased in grayscale on live screenshots. Arial 17 bold is the Mailbox's
# detail count, Arial 20 bold the citizenship contract's town name, Arial 10 bold the crate dialogs' count badge, Arial
# 15 bold "_aa" the quest progress notices (antialiased on a live recording, 2026-10-27), Arial 13 bold "_aa" the
# citizenship grade update's names (RE, characters.md 5).
UI_FONTS = (("Arial", 9, False, None, ""), ("Arial", 10, False, None, ""), ("Arial", 10, True, None, ""),
            ("Arial", 11, False, None, ""),
            ("Arial", 11, True, "antialiased", "_aa"),
            ("Arial", 11, True, None, ""), ("Arial", 12, False, None, ""), ("Arial", 12, False, "antialiased", "_aa"),
            ("Arial", 12, True, None, ""),
            ("Arial", 12, True, "antialiased", "_aa"), ("Arial", 13, False, None, ""), ("Arial", 13, True, None, ""),
            ("Arial", 13, True, "antialiased", "_aa"),
            ("Arial", 14, False, None, ""), ("Arial", 14, True, "antialiased", ""), ("Arial", 15, False, None, ""), ("Arial", 15, True, None, ""),
            ("Arial", 15, True, "antialiased", "_aa"),
            ("Arial", 17, True, None, ""), ("Arial", 20, True, None, ""), ("Arial", 24, False, None, ""),
            ("Tahoma", 11, False, None, ""))
# Whole Effect images converted alongside the basic effects (the tombstone a dead character gets, the summon
# appear effects).
EFFECT_IMAGES = ("Tomb", "Summon", "Quest")


def _parse_avatar(values: list[str]) -> list[tuple[str, int]]:
    parts = []
    for value in values:
        if value == "default":
            parts.extend(DEFAULT_AVATAR)
            continue
        category, _, item_id = value.rpartition(":")
        parts.append((category, int(item_id)))
    return parts


def main(argv: list[str] | None = None) -> int:
    # "@file" reads arguments from a file, one per line (a full reconvert's list passes Windows' command line limit).
    parser = argparse.ArgumentParser(prog="wz_converter", description=__doc__.splitlines()[0],
                                     fromfile_prefix_chars="@")
    parser.add_argument("--client", required=True, type=Path, help="client folder holding Data.wz or split *.wz files")
    parser.add_argument("--project", default=DEFAULT_PROJECT, type=Path, help="Godot project folder (default: %(default)s)")
    parser.add_argument("--asset-root", default="assets",
                        help="folder inside the project to write to (default: %(default)s)")
    parser.add_argument("--encoding", default="cp1252", help="8-bit string encoding: cp1252 (GMS) or cp949 (KMS)")
    parser.add_argument("--maps", nargs="*", type=int, default=[], help="map ids to convert, with their sets and life")
    parser.add_argument("--mobs", nargs="*", type=int, default=[], help="extra mob ids to convert")
    parser.add_argument("--npcs", nargs="*", type=int, default=[], help="extra NPC ids to convert")
    parser.add_argument("--morphs", nargs="*", type=int, default=[],
                        help="transformation ids to convert (Morph/<id>.img, the morph items' spec/morph)")
    parser.add_argument("--bullets", nargs="*", type=int, default=[],
                        help="arrow and throwing star item ids to convert (e.g. 2060000 2070000)")
    parser.add_argument("--equips", nargs="*", type=int, default=[],
                        help="equipment ids to convert: the worn look (avatar part) and the inventory item")
    parser.add_argument("--items", nargs="*", type=int, default=[],
                        help="Consume / Install / Etc / Special item ids to convert (e.g. 2000000 9000000)")
    parser.add_argument("--skills", nargs="*", type=int, default=[],
                        help="character skill ids to convert (e.g. 1000 1001001 2001002)")
    parser.add_argument("--skill-books", nargs="*", type=int, default=[],
                        help="job skill books to convert with all their skills (e.g. 0 100 200 300 400)")
    parser.add_argument("--avatar", nargs="*", default=[],
                        help='avatar parts as "Category:id" (e.g. "Hair:30000", ":2000" for body) or "default"')
    parser.add_argument("--balloon-font-quality", default="default",
                        choices=("default", "nonantialiased", "antialiased", "cleartype"),
                        help="GDI quality chat balloon text is drawn with (default: %(default)s, the system setting)")
    parser.add_argument("--ui", nargs="*", default=[],
                        help="declarative UI window images to convert, by name (e.g. StatusBar for UI/StatusBar.img)")
    parser.add_argument("--sounds", nargs="*", default=[],
                        help="sounds to convert by name (e.g. Bgm00/FloralLife); --maps adds each map's BGM")
    parser.add_argument("--login", action="store_true",
                        help="convert the login stage: UI/MapLogin.img (its sets and BGM) and UI/Login.img")
    parser.add_argument("--pets", action="store_true",
                        help="convert every pet, pet equip and the pet effects (decomp/spec/pets.md)")
    parser.add_argument("--pet-behavior", action="store_true",
                        help="convert the house pets' behavior tree (Etc/HousingPetBehavior.img); --pets adds it")
    parser.add_argument("--cash-shop", action="store_true",
                        help="convert the Cash Shop's catalog and every item it sells (and the CashShopUI layout)")
    parser.add_argument("--quests", action="store_true",
                        help="convert every quest (Quest/QuestData) and the quest index (NPCs' quests, QuestCategory)")
    parser.add_argument("--include-unreleased", action="store_true",
                        help="also convert the images a .ms pack's pack_ignore.txt lists (e.g. CW's 3rd-job skills)")
    parser.add_argument("--texture-map", type=Path,
                        help="write a JSON file mapping each texture's former per-frame PNG path to its atlas page "
                             "and region (for migrating saved scenes made before atlases)")
    parser.add_argument("--physics-client", type=Path,
                        help="client folder to take Map/Physics.img from (defaults to --client when it has one)")
    args = parser.parse_args(argv)

    started = time.perf_counter()
    context = ExportContext(WzFileSystem(args.client, args.encoding, args.include_unreleased), args.project,
                            args.asset_root)
    _log(f"client: {', '.join(f'{a.path.name} ({a.region}, v{a.version})' for a in context.wz.archives)}")
    if context.wz.packs:
        _log(f"packs: {', '.join(f'{p.path.name} ({len(p.entries)} images)' for p in context.wz.packs)}; "
             f"{len(context.wz.unreleased)} unreleased images "
             f"{'included' if args.include_unreleased else 'hidden'}")

    physics_wz = WzFileSystem(args.physics_client, args.encoding) if args.physics_client else context.wz
    if physics_wz.has_image(PHYSICS_IMAGE):
        _log(f"physics -> {export_physics(ExportContext(physics_wz, args.project, args.asset_root))}")
    else:
        _log("physics: no Map/Physics.img in this client; the PhysicsConstants defaults apply")

    if context.wz.has_image(MAKE_CHAR_INFO_IMAGE):
        _log(f"creation rules -> {export_creation_rules(context)}")

    references = MapReferences()
    # A name without a "/" is a whole Sound image ("Game", "Mob").
    sounds = []
    for name in args.sounds:
        sounds += sound_names(context, name) if "/" not in name else [name]
    for map_id in args.maps:
        _log(f"map {map_id} -> {export_map(context, map_id, references)}")
        bgm = context.wz.image(map_image_path(context.wz, map_id)).get_string("info/bgm")
        if bgm and bgm not in sounds:
            sounds.append(bgm)
    if args.login and context.wz.has_image(LOGIN_STAGE_IMAGE):
        _log(f"login stage -> {export_map(context, LOGIN_STAGE_ID, references, LOGIN_STAGE_IMAGE, LOGIN_STAGE_OUTPUT)}")
        login_image = context.wz.image("UI/Login.img")
        # The steps name BgmUI images ("TitleClassic").
        bgms = [f"BgmUI/{login_image.get_string(f'BGM/{step}')}" for step in ("Title", "ServerSelect", "CharSelect",
                                                                                 "NewChar")]
        for bgm in [context.wz.image(LOGIN_STAGE_IMAGE).get_string("info/bgm"), *bgms]:
            if bgm and bgm not in sounds:
                sounds.append(bgm)
        if "Login" not in args.ui:
            args.ui.append("Login")
    for name in sounds:
        _log(f"sound {name} -> {export_sound(context, name)}")
    for name in sorted(references.tile_sets):
        _log(f"tile set {name} -> {export_tile_set(context, name)}")
    for name in sorted(references.object_sets):
        _log(f"object set {name} -> {export_object_set(context, name)}")
    for name in sorted(references.background_sets):
        _log(f"background set {name} -> {export_background_set(context, name)}")
    references.mobs.update(args.mobs)
    # Mobs bring their skills, and summon skills bring the mobs they summon.
    skills: set[tuple[int, int]] = set()
    pending = list(references.mobs)
    while pending:
        for skill in mob_skill_levels(context, pending.pop()):
            if skill in skills:
                continue
            skills.add(skill)
            for summoned in mob_skill_summons(context, *skill):
                if summoned not in references.mobs:
                    references.mobs.add(summoned)
                    pending.append(summoned)
    for mob_id in sorted(references.mobs):
        _log(f"mob {mob_id} -> {export_mob(context, mob_id)}")
    for skill_id, level in sorted(skills):
        _log(f"mob skill {skill_id} level {level} -> {export_mob_skill(context, skill_id, level)}")
    for reactor_id in sorted(references.reactors):
        _log(f"reactor {reactor_id} -> {export_reactor(context, reactor_id)}")
    references.npcs.update(args.npcs)
    for npc_id in sorted(references.npcs):
        _log(f"npc {npc_id} -> {export_npc(context, npc_id)}")

    for morph_id in sorted(set(args.morphs)):
        _log(f"morph {morph_id} -> {export_morph(context, morph_id)}")

    _log(f"damage numbers -> {export_damage_numbers(context)}")
    _log(f"basic effects -> {export_basic_effects(context)}")
    _log(f"map effects -> {export_map_effects(context)}")
    _log(f"item effects -> {export_item_effects(context)}")
    for name in EFFECT_IMAGES:
        _log(f"effect {name} -> {export_effect_image(context, name)}")
    if args.maps:
        _log(f"portal sprites -> {export_portal_sprites(context)}")
        _log(f"map helper -> {export_map_helper(context)}")
        _log(f"area codes -> {export_area_codes(context)}")
        _log(f"field generator -> {export_field_generator(context)}")
        _log(f"map clock -> {export_map_clock(context)}")
        _log(f"world maps -> {', '.join(export_world_maps(context))}")
        # NPCs speak in "npc"; players in their balloon id's style, "0" for a new character.
        for style in chat_balloon_styles(context.wz):
            _log(f"chat balloon {style} -> {export_chat_balloon(context, style, args.balloon_font_quality)}")
    for ui_name in args.ui:
        _log(f"ui {ui_name} -> {export_ui_layout(context, ui_name)}")
    if args.ui:
        # The UI's text fonts (drawn by GDI like the client; aliased with --balloon-font-quality nonantialiased,
        # as in Classic World).
        for face, size, bold, quality, suffix in UI_FONTS:
            _log(f"ui font {face} {size}{' bold' if bold else ''}{suffix} -> "
                 f"{export_ui_font(context, face, size, bold, quality or args.balloon_font_quality, suffix)}")
    avatar_parts = _parse_avatar(args.avatar)
    if avatar_parts:
        _log(f"hit effects -> {export_hit_effects(context)}")
        _log(f"avatar layers -> {export_avatar_layers(context)}")
        _log(f"cash weapon links -> {export_cash_weapon_links(context)}")
    for category, item_id in avatar_parts:
        _log(f"avatar part {category or 'base'}:{item_id} -> {export_avatar_part(context, category, item_id)}")
        afterimage = context.wz.image(character_image_path(category, item_id)).get_string("info/afterImage")
        if afterimage:
            _log(f"afterimage {afterimage} -> {export_afterimage(context, afterimage)}")

    for item_id in args.bullets:
        _log(f"bullet {item_id} -> {export_bullet(context, item_id)}")

    for item_id in args.items:
        _log(f"item {item_id} -> {export_item(context, item_id)}")
    if args.equips and not avatar_parts:
        _log(f"avatar layers -> {export_avatar_layers(context)}")
        _log(f"cash weapon links -> {export_cash_weapon_links(context)}")
    for item_id in args.equips:
        category = equip_category(item_id)
        if category is None or not context.wz.has_image(character_image_path(category[0], item_id)):
            _log(f"equip {item_id}: not in the client")
            continue
        _log(f"equip {item_id} -> {export_avatar_part(context, category[0], item_id)}, "
             f"{export_equip_item(context, item_id)}")
        afterimage = context.wz.image(character_image_path(category[0], item_id)).get_string("info/afterImage")
        if afterimage:
            _log(f"afterimage {afterimage} -> {export_afterimage(context, afterimage)}")
    book_skills: list[int] = []
    for job in args.skill_books:
        _log(f"skill book {job} -> {export_skill_book(context, job)}")
        book_skills += book_skill_ids(context, job)
    for skill_id in dict.fromkeys(args.skills + book_skills):
        _log(f"skill {skill_id} -> {export_skill(context, skill_id)}")

    if args.pets:
        for pet_id in pet_ids(context):
            _log(f"pet {pet_id} -> {export_pet(context, pet_id)}")
        for item_id in pet_equip_ids(context):
            _log(f"pet equip {item_id} -> {export_pet_equip(context, item_id)}")
        _log(f"pet effects -> {export_pet_effects(context)}")
    if args.pets or args.pet_behavior:
        _log(f"pet behavior -> {export_pet_behavior(context)}")

    if args.cash_shop:
        _log(f"cash shop -> {export_cash_shop(context)}")
        # The preview pane's small field (footholds, a ladder, the spawn portal), like the login stage.
        if context.wz.has_image(CASH_SHOP_PREVIEW_IMAGE):
            preview = export_map(context, -2, MapReferences(), CASH_SHOP_PREVIEW_IMAGE, CASH_SHOP_PREVIEW_OUTPUT)
            _log(f"cash shop preview -> {preview}")
        for item_id in sold_item_ids(context):
            category = equip_category(item_id)
            if 5000000 <= item_id <= 5000099:
                _log(f"cash pet {item_id} -> {export_pet(context, item_id)}")
            elif category is not None and context.wz.has_image(character_image_path(category[0], item_id)):
                if category[0] == "PetEquip":
                    _log(f"cash pet equip {item_id} -> {export_pet_equip(context, item_id)}")
                else:
                    _log(f"cash equip {item_id} -> {export_avatar_part(context, category[0], item_id)}, "
                         f"{export_equip_item(context, item_id)}")
            else:
                _log(f"cash item {item_id} -> {export_item(context, item_id)}")

    if args.quests:
        _log(f"quests -> {export_quests(context)}")

    if args.texture_map:
        args.texture_map.write_text(json.dumps(
            {old: [page, [rect.x, rect.y, rect.width, rect.height]] for old, (page, rect) in context.texture_map.items()},
            separators=(",", ":")), encoding="utf-8")
        _log(f"texture map ({len(context.texture_map)} textures) -> {args.texture_map}")
    # The editor's Data dock reads this summary of everything the asset root now holds.
    build_index(args.project, args.asset_root, _log)
    _log(f"done:{len(context.written)} files in {time.perf_counter() - started:.1f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
