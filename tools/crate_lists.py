"""Builds src/server/data/crates.json: each Mystery Fashion Crate's items (decomp/spec/login-and-channels.md
"The Cash Shop window" 7: CW's server sends the lists) with Nexon's published rates.

A crate holds one or more dated configurations, newest last. Only the plain Mystery Fashion Crate (5222000)
rotates: Nexon swaps its 50 pieces every two weeks, and each swap is a new entry here. The others have a single
configuration with no date, so they are always current. The server picks a configuration with the
`[crates] date` rule and falls back to the newest one.

Items are given by id: MeowDB's crate simulator renders each piece's own icon, so its ids are the source
(meowdb.com/msclassic/fashion-crate-sim, read 2026-12-05), and this script only checks each id and name against
the client's String/Eqp.img. The rates are the ones Nexon published, which that page cites:
nexon.com/maplestory/general-post/46331 (Mystery Fashion Crate), 45538 (Founder's), 45659 (Aurora),
46524 (Halloween), 48411 (Black Friday) and 49178 (Holiday).

The Holiday crate's ids were resolved by name against the client instead, and every piece Nexon calls
dyeable carries `colorvar 1` while its two rings do not, which is the list agreeing with itself.

Run from tools/: python crate_lists.py ../decomp/bin/2026-11-24
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from wz_converter.wz import WzFileSystem  # noqa: E402

## Crate item id -> [(the date its configuration went on sale, "<item id>|<name>|<rate %>" a line)], newest last.
CRATES: dict[int, list[tuple[str, str]]] = {
    5222000: [
        ('2026-10-21', """1047042|Black Blazer|1
1067030|Black Suit Pants|1
1007140|Cute Mouse Ears|1
1027029|Frameless Glasses|1
1017013|Gentleman's Mustache|1
1107014|Heart Balloon|1
1107007|Michael Wings|1
1027008|Orange Hard-Rimmed Glasses|1
1007111|Race Ace Cap|1
1047060|Ragged Top|1
1037002|Silver Earrings|1
1007138|Stylish Pink Cotton Cap|1
1047096|Superstar Hoodie|1
1067047|Torn-up Jeans|1
1702014|Toy Rifle|1
1047097|Black "Hit Me" Shirt|1.5
1067052|Blue Bell Dress|2
1047069|Blue Frill Blouse|2
1057090|Buddy Overall Jeans (Blue)|2
1057096|Buddy Overall Jeans (Red)|2
1057012|Green Overall|2
1702003|Plastic Slingshot|2
1007056|Starred Hunting Hat|2
1007090|Beige Checkered Hat|2.5
1047092|Black Cardigan Set|2.5
1077054|Black Classic Sneakers|2.5
1077000|Black Dress Shoes|2.5
1057088|Brown Casual Look|2.5
1077100|Brown Dress Shoes|2.5
1047091|Cherry Layered T|2.5
1047061|Crusader T-Shirt|2.5
1067092|Denim Wrinkled Skirt|2.5
1007105|Detective Hat|2.5
1067012|Faded Bell-Bottom Jeans|2.5
1007141|Kitty Camping Hat|2.5
1047000|Orange Hooded Vest|2.5
1057019|Premium Trenchcoat|2.5
1007004|Puffy Brown Hat|2.5
1057048|Race Ace Suit|2.5
1077040|Race Queen Boots|2.5
1057069|Race Queen Uniform|2.5
1077055|Velcro High Tops|2.5
1067049|Washed Jeans|2.5
1007073|White Beanie|2.5
1047041|White Casual Suit|2.5
1067041|Wild Pants|2.5
1077004|Camping Boots|3
1007002|Green Camping Hat|3
1047005|Green Camping Shirt|3
1067003|Green Camping Shorts|3"""),
        ('2026-11-04', """1017015|Bandage Strip|1
1077020|Bunny Slippers|1
1107013|Cuddle Bear|1
1027028|Green Sports Goggles|1
1027022|Medical Eye Patch|1
1047044|Old School Blazer|1
1067045|Old School Uniform Pants|1
1702019|Pillow|1
1702017|Pink Rabbit Puppet|1
1007137|Superstar Headphones|1
1702013|Teddy Bear|1
1112217|Teddy Bear Chat Ring|1
1702026|White Rabbit's Foot|1
1067078|Amorian Pink Skirt|2
1077030|Big Rabbit Feet|2
1057094|Black Fur Wrap Coat|2
1057089|Blue Kitty Hood|2
1007058|Blue Pajama Hat|2
1057128|Blue Snow Flower Wear|2
1047135|Bomber Jacket|2
1057057|Bunny Costume|2
1007053|Bunny Hat|2
1067079|Bunny-Padded Snowboard Pants|2
1007132|Grey Visor Beanie|2
1017088|Ice Cold Red|2
1057095|Kitty Hoodie|2
1107016|My Buddy Rex|2
1047075|Old School Uniform Top|2
1007072|Olive Beanie|2
1067174|Patched Denim Jeans|2
1047094|Pelvis Hoodie|2
1047089|Pink Down Parka|2
1067013|Pink Snowboard Pants|2
1047015|Pink Snowboard Top|2
1047095|Red Hooded Coat|2
1057099|Teddy Bear Costume|2
1007133|Teddy Bear Headgear|2
1077018|Blue Marble Slippers|3
1067018|Blue Polka-Dot Pajama Pants|3
1047021|Blue Polka-Dot Pajama Top|3
1077058|Mix-n-Match Sneakers|3
1007103|Old School Uniform Hat|3
1067065|Old School Uniform Skirt|3
1077023|Pink Galoshes|3
1007274|Pink Knitted Gumball|3
1007043|Starry Sky Blue Beanie|3
1087019|Teddy Bear Gloves|3
1077053|Teddy Bear Shoes|3
1077087|White High Top|3
1007074|Woodsman Hat|3"""),
        ('2026-11-18', """1027016|Blue Aviator Shades|1
1107038|Blue Book Bag|1
1107041|Dragonfly Wings|1
1107026|Moon and Sun Cape|1
1077120|Penguin Slippers|1
1107063|Tania Cloak|1
1087045|Tania Gloves|1
1702146|Tania Sword|1
1702239|Yo Yo|1
1017019|5 O'Clock Shadow|1.5
1007219|Angelic Ribbon|1.5
1037007|Beaded Cross Earrings|1.5
1027025|White Toy Shades|1.5
1067142|Light Blue Ripped Jeans|2
1057437|Man's Shirts|2
1047221|Monotone Jacket|2
1057317|Moon Bunny Costume|2
1087040|Moon Bunny Gloves|2
1007366|Moon Bunny Headgear|2
1077124|Moon Bunny Paws|2
1047107|Muscle Man T|2
1047148|Orange Hooded Zip-Up|2
1067044|Pre-School Pants|2
1047104|Prep School Uniform|2
1067083|Prep School Uniform Pants|2
1057168|Prep Uniform|2
1007522|Red Loose-Fit Beanie|2
1047164|Skull Shirt|2
1057203|Strawberry Milk Dress|2
1007207|Strawberry Milk Frill Bonnet|2
1077179|Strawberry Shoes|2
1047122|Tania Bolero|2
1077139|Tania En Fuego|2
1047108|Tania Tailored Jacket|2
1067085|Tania Tartan Pants|2
1067101|Tania Tartan Skirt|2
1007376|Tweed Headband|2
1007341|White Tiger Hat|2
1007304|Winged Cap|2
1077125|Booster Shoes|3
1067029|Denim Cargos|3
1067146|Jewel Chain Jeans|3
1057182|Leopard Print Coat|3
1007196|Leopard Print Hat|3
1077084|Leopard Print Shoes|3
1067096|Pink Layered Skirt|3
1047244|Pink Sweater|3
1057298|Red Hip Hop|3
1057400|Rising Star Baggy Digs|3
1047218|Sky Rider Jacket|3"""),
        ('2026-12-02', """1017092|Apple Bubble Gum|1
1007328|Black Snowboard Helmet|1
1017056|Eye Scar|1
1007045|Khaki Goggled Beanie|1
1007355|Paper Boat Hat|1
1702260|Pink Angel Syringe|1
1107030|Pink Ribbon|1
1107043|Newspaper Cape|1.5
1007337|Angora Hat|2
1047118|Angora Mustang|2
1057277|Big Kimono|2
1047255|Black Rider Jacket|2
1057295|Black Snowboard Overall|2
1047217|Bohemian Hooded Jacket|2
1067023|Cargo Pants|2
1057348|Coastal Winter Wear|2
1702089|Frog Claw|2
1077086|Gothic Boots|2
1007206|Gothic Headband|2
1007205|Gothic Mini Hat|2
1057200|Gothic Overall|2
1057392|Japanesque Dress|2
1077061|Kimono Shoes|2
1057192|Navy Blue Au Luxe|2
1047186|Orange Pea Coat|2
1087075|Ramling Fur Glove|2
1007718|Ramling Hair Pin|2
1057435|Ramling PJs|2
1077234|Ramling Slippers|2
1057335|Sky Blue Padded Coat|2
1077114|Snowboard Boots|2
1087043|Snowflake Gloves|2
1067119|White Faded Jeans|2
1067010|Yellow Snowboard Pants|2
1047011|Yellow Snowboard Top|2
1007627|Bat Costume Hood|2.5
1047271|Bat Costume Sweater|2.5
1077151|Black High Tops|2.5
1047136|Blue Down Parka|2.5
1067164|Dark Purple Jeans|2.5
1067100|Denim Skirt & Striped Sox|2.5
1067026|Hip Hop Jeans|2.5
1057228|Pink Angel Uniform|2.5
1007211|Pink Angel Wing Cap|2.5
1077089|Pink Angel Wing Shoes|2.5
1047138|Pink Wool Jacket|2.5
1047145|Red Turtleneck Sweater|2.5
1067043|Red Wild Pants|2.5
1067055|Rolled-Up Jeans|2.5
1047236|Vintage Hoodie Jacket|2.5"""),
    ],
    5222001: [
        ('', """1007077|Angel Halo|1
1702004|Angel Wand|1
1107011|Baby Angel Wings|1
1027004|Black Sunglasses|1
1007136|Bunny Earmuffs|1
1007142|Bunny Ears|1
1702022|Cherub's Bow|1
1017022|Dollish Pink|1
1107015|Orange Mushroom Balloon|1
1702010|Orange Toy Hammer|1
1037003|Slime Earrings|1
1077029|Slime Slippers|1
1047025|Slime T-Shirt|1
1057020|Toga|1
1112222|White Label Ring|1
1702012|Yellow Spatula|1
1007046|Blue Cap|2
1007139|Sailor Hat|2
1057091|Sailor Outfit|2
1057093|White Ribboned Sailor Dress|2
1047027|Beetle Long Sleeve|2.5
1007116|Beret|2.5
1077056|Black Enamel Shoes|2.5
1007061|Blue Bucket Hat|2.5
1087020|Blue Watch|2.5
1067076|Butterfly Skirt|2.5
1007003|Cat Hat|2.5
1057049|Cat Suit|2.5
1077017|Gold Kitty Slippers|2.5
1067015|Jean Shorts|2.5
1112215|Kitty Chat Ring|2.5
1067001|Lined Hip-Hop Pants|2.5
1007091|Meshcap|2.5
1047043|Orange Baseball Jacket|2.5
1047090|Orange Hooded Shirt|2.5
1047035|Pink Allstar|2.5
1057097|Purple Dorothy Dress|2.5
1047082|Rainbow Knit|2.5
1047072|Red Sailor Shirt|2.5
1067056|Red Sailor Skirt|2.5
1047076|Red Trainer Jacket|2.5
1067060|Red Trainer Pants|2.5
1007134|Reggae Hat|2.5
1067009|Ripped Jeans|2.5
1047093|Tourist T|2.5
1047037|White Hooded Vest|2.5
1067027|White Jeans|2.5
1077057|Yellow Rainbow Sneaks|2.5
1007096|Patissier Hat|3
1057022|Patissier Uniform|3"""),
    ],
    5222002: [
        ('', """1017000|Battle Scar|1
1702326|Cat Soul|1
1107065|Count Dracula Cape|1
1007367|Demon Goblin|1
1107012|Devil Wings|1
1702325|Evil Skull|1
1107006|Gargoyle Wings|1
1027019|Skull Patch|1
1702036|Witch's Broomstick|1
1087006|Black Bandage|2
1057040|Black Coat of Death|2
1057003|Blue Chinese Undead Costume|2
1007013|Blue Chinese Undead Hat|2
1087005|Brown Bandage|2
1107052|Coffin of Gloom|2
1007706|Dark Devil Hat|2
1007525|Devil Horns|2
1007287|Devilish Horns|2
1057058|Ghost Suit|2
1702096|Glowing Pumpkin Basket|2
1007104|Hat of Death|2
1007489|Iljimae Mask|2
1017074|Maple-Stein Face|2
1007368|Maple-Stein Head|2
1007135|Mummy Hat|2
1017021|Mummy Mask|2
1057100|Mummy Suit|2
1067020|Prisoner Pants|2
1047023|Prisoner Top|2
1007465|Pumpkin Hat|2
1007362|Pumpkin Headgear|2
1057346|Pumpkin Suit|2
1077099|Ragged Gomushin|2
1087036|Skull Gloves|2
1047058|Skull T-Shirt|2
1057354|Stealth Suit|2
1007033|Tiger Mask|2
1087018|White Bandage|2
1057053|Witch Clothes|2
1007115|Witch Hat|2
1057024|Grey Skull Overall|2.5
1057025|Red Skull Overall|2.5
1077014|Black Leather Boots|3
1077034|Black Shoes of Death|3
1067166|Bone Buckled Slacks|3
1057052|Dark Enamel Suit|3
1057036|Dark Suit|3
1057037|Ghost Costume|3
1007102|Scream Mask|3
1007374|Skull Beanie|3"""),
    ],
    5222003: [
        ('', """1702242|Alien Mug|1
1702024|Blazing Sword|1
1107025|Chained Princess Chain|1
1057124|Chained Princess Coat|1
1107024|Dark Musician Scarf|1
1112144|Frog Label Ring|1
1702130|Slime Stick|1
1702225|Strawberry Basket|1
1027095|Aviator Shades|1.5
1017054|Blush|1.5
1027050|Butterfly Ball Mask|1.5
1702052|Elizabeth Fan|1.5
1112259|Frog Word Bubble Ring|1.5
1007514|Maid Headband|1.5
1047213|80's Knit Pullover|2
1107023|Cat Lolita Cape|2
1027081|Chained Princess Face Accessory|2
1007190|Chained Princess Ribbon|2
1077153|Chained Princess Shoes|2
1057105|Dark Musician Coat|2
1007157|Dark Musician Headphones|2
1077152|Dark Musician Shoes|2
1057218|Elizabeth Dress|2
1087028|Elizabeth Gloves|2
1007208|Elizabeth Hat|2
1057291|Hip Hop Sweats|2
1057229|Little Red Riding Dress|2
1087038|Love Gloves|2
1057209|Maid Dress|2
1007325|Mushroom Hair Pin|2
1007431|Pierced Apple|2
1057101|Pink Pop Suit|2
1007212|Red Hood Bandana|2
1007324|Slime Hair Pin|2
1027002|Yellow Shades|2
1087069|Cat Lolita Gloves|2.5
1077223|Cat Lolita Shoes|2.5
1007223|Fluffy Cat Hood|2.5
1057253|Fluffy Cat Outfit|2.5
1107022|Lucia Cape|2.5
1007641|Lucia Hat|2.5
1057431|Lucia Outfit|2.5
1077082|Maid Shoes|2.5
1047165|Black Skull Hooded Vest|3
1067195|Funky Xylophone Leggings|3
1067137|Low-Rise Ripped Jeans|3
1077092|Lucia Shoes|3
1067197|Rabbit Bottom|3
1047272|Rabbit Top|3
1077090|Red Ribbon Shoes|3"""),
    ],
    5222004: [
        ('', """1107033|Christmas Cape|1
1087051|Neon Amulet|1
1702196|Rudolph Stick|1
1702197|Santa Buddy|1
1702008|Santa Sack|1
1037008|Snow Earrings|1
1107079|Snowman Cape|1
1112277|Snowy Christmas Chat Ring|1
1112161|Snowy Christmas Label Ring|1
1017111|Star Face Painting|1
1702119|White Seal Pillow|1
1057179|Santa Girl Overall|1.5
1057397|Christmas Casual Outfit|2
1007520|Maplemas Light Hairband|2
1057054|Mrs. Claus Costume|2
1007428|Raccoon Earmuffs|2
1017007|Santa Beard|2
1077063|Santa Boy Boots|2
1007158|Santa Boy Hat|2
1057106|Santa Boy Overall|2
1077083|Santa Girl Boots|2
1007195|Santa Girl Hat|2
1087007|Santa Gloves|2
1007034|Santa Hat|2
1057294|Snowman Costume|2
1087034|Snowman Gloves|2
1007326|Snowman Mask|2
1077033|Black Santa Boots|2.5
1067143|Brown Bubble Jeans|2.5
1047031|Christmas Padded Jacket|2.5
1077146|Fluffy Slippers|2.5
1047170|Orange Snowflake Sweater|2.5
1067165|Plaid Roll-Up Jeans|2.5
1047141|Preppy Red and White|2.5
1067024|Red Checkered Pants|2.5
1047030|Red Double Coat|2.5
1007075|Red Festive Gumball|2.5
1047216|Red Plaid Duffle Coat|2.5
1077038|Red Santa Boots|2.5
1047033|Red Sweater|2.5
1067144|Red and Black Warm-ups|2.5
1007078|Reindeer Hat|2.5
1057021|Reindeer Suit|2.5
1007769|Rudi's Hat|2.5
1057442|Rudi's Outfit|2.5
1077127|Rudolph Slippers|2.5
1047032|Snowman Padded Jacket|2.5
1067187|Two-Tone White Jeans|2.5
1067025|White Checkered Pants|2.5
1007076|White Festive Gumball|2.5"""),
    ],
    5222100: [
        ('', """1702048|Soft Chocolate Fondue Scepter|1.5
1007144|White Choco Bunny|1.5
1027037|Blank Eye Patch|2
1017024|Choco Candy Cookie|2
1702047|Detective Glass|2
1017023|Heartbreaker Lips|2
1702046|Starlight Heart Scepter|2
1077060|Cacao Bear Shoes|2.5
1087021|Chocolate Ribbon|2.5
1057092|Splash Choco Boy|2.5
1057098|Splash Choco Girl|2.5
1047098|Loose Fit Sweater|4.5
1067080|Stocking Shorts|4.5
1007145|Black Cat Beanie|5
1007143|Heart Sunglasses|5
1067081|Hearts Tights|5
1007147|Orange Cat Beanie|5
1047099|Pink Bunny Sweater|5
1077059|Pink Elephant Slippers|5
1047100|Red Check Rider|5
1007146|Sky Blue Cat Beanie|5
1067082|Violet Dot Jeans|5
1112231|Chocolate Chat Ring|5.75
1112113|Chocolate Label Ring|5.75
1112223|Ink-and-Wash Painting Name Tag Ring|5.75
1112227|Ink-and-Wash Thought Bubble Ring|5.75"""),
    ],
}


def main() -> int:
    wz = WzFileSystem(Path(sys.argv[1]), "cp1252", False)
    names: dict[int, str] = {}
    root = wz.image("String/Eqp.img").child("ClassicWorld").resolve()
    for folder in root:
        for entry in folder.resolve():
            if entry.name.isdigit():
                names[int(entry.name)] = entry.resolve().get_string("name")
    out: dict[str, list[dict]] = {}
    problems: list[str] = []
    for crate, configs in CRATES.items():
        written = []
        for date, text in configs:
            items = []
            total = 0.0
            for line in text.splitlines():
                item_id, name, rate = line.split("|")
                item_id = int(item_id)
                client = names.get(item_id)
                if client is None:
                    problems.append(f"{crate} {date}: {item_id} ({name}) is not in the client")
                    continue
                if client.strip().lower() != name.strip().lower():
                    problems.append(f"{crate} {date}: {item_id} is {client!r}, listed as {name!r}")
                # The gender a cash equip is for, from its id's fourth digit (0 / 5 male, 1 / 6 female, else both).
                digit = item_id // 1000 % 10
                gender = 0 if digit in (0, 5) else 1 if digit in (1, 6) else 2
                items.append({"item_id": item_id, "name": client, "rate": float(rate), "gender": gender})
                total += float(rate)
            if abs(total - 100.0) > 0.001:
                problems.append(f"{crate} {date}: the rates add up to {total}, not 100")
            written.append({"from": date, "items": items})
        out[str(crate)] = written
    target = Path(__file__).parent.parent / "src/server/data/crates.json"
    target.write_text(json.dumps(out, indent=1), encoding="utf-8", newline="\n")
    for crate, configs in out.items():
        print(crate, [(c["from"] or "always", len(c["items"])) for c in configs])
    for problem in problems:
        print("PROBLEM:", problem)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
