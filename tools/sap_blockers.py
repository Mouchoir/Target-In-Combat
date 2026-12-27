"""Lists what stops Sap on WoW Forever, from the game's own spell data.

Rules.lua keeps a list of buffs that make a humanoid unsappable. This script rebuilds the
facts behind it from the client tables published on wago.tools (product "wowf"), so the
list can be checked again after a game patch instead of trusting memory:

    python tools/sap_blockers.py [build]

Without a build it takes the latest Forever build. Tables are cached in the system temp
folder. Standard library only.
"""
import csv
import io
import json
import pathlib
import sys
import tempfile
import urllib.request

SITE = "https://wago.tools"
TABLES = ["SpellName", "SpellEffect", "SpellCategories", "SpellTargetRestrictions",
          "SpellShapeshiftForm", "SpellClassOptions", "SpellLevels", "SkillLineAbility"]
SAP = 6770
APPLY_AURA = {"6", "27", "35", "65"}
MOD_SHAPESHIFT, SCHOOL_IMMUNITY, MECHANIC_IMMUNITY = "36", "39", "77"
PHYSICAL = 1
HUMANOID_BIT = 1 << 6  # creature type 7


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": "sap-blockers"})
    with urllib.request.urlopen(request, timeout=120) as reply:
        return reply.read().decode("utf-8")


def latest_build():
    return json.loads(fetch(f"{SITE}/api/builds"))["wowf"][0]["version"]


def table(name, build, cache):
    path = cache / f"{name}.csv"
    if not path.exists():
        path.write_text(fetch(f"{SITE}/db2/{name}/csv?build={build}"), encoding="utf-8")
    return list(csv.DictReader(io.StringIO(path.read_text(encoding="utf-8"))))


def main():
    build = sys.argv[1] if len(sys.argv) > 1 else latest_build()
    cache = pathlib.Path(tempfile.gettempdir()) / "sap_blockers" / build
    cache.mkdir(parents=True, exist_ok=True)
    data = {name: table(name, build, cache) for name in TABLES}
    names = {row["ID"]: row["Name_lang"] for row in data["SpellName"]}
    print(f"Forever build {build}\n")

    sap = str(SAP)
    category = next(row for row in data["SpellCategories"] if row["SpellID"] == sap)
    target = next(row for row in data["SpellTargetRestrictions"] if row["SpellID"] == sap)
    mechanic = category["Mechanic"]
    mask = int(target["TargetCreatureType"])
    print(f"Sap ({sap}): mechanic {mechanic}, creature type mask {mask:#x}"
          f" ({'humanoids only' if mask == HUMANOID_BIT else 'NOT humanoids only, review Rules.lua'})\n")

    print("Shapeshifts that change the creature type (0 = the type stays):")
    form_type = {row["ID"]: row["CreatureType"] for row in data["SpellShapeshiftForm"]}
    form_name = {row["ID"]: row["Name_lang"] for row in data["SpellShapeshiftForm"]}
    for row in data["SpellEffect"]:
        if row["Effect"] in APPLY_AURA and row["EffectAura"] == MOD_SHAPESHIFT:
            form = row["EffectMiscValue_0"]
            if form_name.get(form):
                print(f"  {row['SpellID']:>8} {names.get(row['SpellID'], '?'):<28}"
                      f" form {form:>2} {form_name[form]:<18} creature type {form_type.get(form)}")

    # A spell the players can have: class spell, learnable, or with a level.
    player = set(row["SpellID"] for row in data["SpellClassOptions"] if row["SpellClassSet"] != "0")
    player |= set(row["Spell"] for row in data["SkillLineAbility"])
    player |= set(row["SpellID"] for row in data["SpellLevels"]
                  if row["SpellLevel"] != "0" or row["BaseLevel"] != "0")
    reasons = {}
    for row in data["SpellEffect"]:
        if row["Effect"] not in APPLY_AURA:
            continue
        aura, misc = row["EffectAura"], int(row["EffectMiscValue_0"])
        if aura == MECHANIC_IMMUNITY and str(misc) == mechanic:
            reasons.setdefault(row["SpellID"], set()).add("immune to the sapped mechanic")
        elif aura == SCHOOL_IMMUNITY and misc & PHYSICAL:
            reasons.setdefault(row["SpellID"], set()).add("immune to physical spells")
    print("\nBuffs that stop Sap, among the spells players can have:")
    for spell in sorted(reasons, key=lambda s: (names.get(s, "?"), int(s))):
        if spell in player:
            print(f"  {spell:>8} {names.get(spell, '?'):<34} {', '.join(sorted(reasons[spell]))}")
    print("\nNPC-only spells of that list do no harm in Rules.lua; a new player spell must be added.")


if __name__ == "__main__":
    main()
