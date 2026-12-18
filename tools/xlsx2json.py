import openpyxl, json, sys, os, re
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
wb = openpyxl.load_workbook(src, read_only=True, data_only=True)
translit = {"Читай_мене":"readme","Боги":"gods","Раси":"races","Королівства":"kingdoms","Релігії":"religions","Рідкість":"rarity","Рівні_навичок":"skill_levels","Навички":"skills","Стати":"stats","Професії":"professions","Стихії":"elements","Кола_магії":"magic_circles","Істоти":"creatures","Ресурси":"resources","Одяг":"clothing","Книги":"books","Інгредієнти":"ingredients","Посуд_і_обладнання":"equipment","Рецепти":"recipes","Формули":"formulas","Константи":"constants","Імена":"names","Прізвиська":"epithets","Місця_походження":"origins","Правила_імен":"name_rules","Події":"events","Календар":"calendar","Свята":"holidays","Діалоги":"dialogues","Змінні_діалогів":"dialogue_vars","Відповіді_гравця":"player_replies","Ранги_гільдії":"guild_ranks","Завдання_гільдії":"guild_quests","Іспити_гільдій":"guild_exams","Рівні_підземель":"dungeon_tiers","Підземелля":"dungeons","Здобич_підземель":"dungeon_loot","Загадки_і_пасхалки":"puzzles","Музика":"music","Звуки":"sounds","Джерела_звуків":"sound_sources","Озвучка":"voice","Баланс_навичок":"balance_skills","Баланс_шкоди":"balance_damage","Баланс_цін":"balance_prices","Баланс_ваги":"balance_weight"}
index = {}
for ws in wb.worksheets:
    rows = [list(r) for r in ws.iter_rows(values_only=True)]
    rows = [r for r in rows if any(c is not None and str(c).strip() != "" for c in r)]
    name = translit.get(ws.title, re.sub(r'\W+','_',ws.title))
    if not rows: continue
    hdr = rows[0]
    tabular = sum(1 for h in hdr if h not in (None,"")) >= 2 and not ws.title.startswith(("Баланс","Читай"))
    if tabular:
        keys = [str(h).strip() if h not in (None,"") else f"col{i}" for i,h in enumerate(hdr)]
        data = []
        for r in rows[1:]:
            d = {}
            for k,v in zip(keys, r):
                if v is None: v = ""
                if isinstance(v, float) and v.is_integer(): v = int(v)
                d[k] = v
            data.append(d)
    else:
        data = [[("" if c is None else c) for c in r] for r in rows]
    json.dump({"sheet": ws.title, "tabular": tabular, "rows": data}, open(f"{out}/{name}.json","w",encoding="utf-8"), ensure_ascii=False, indent=1)
    index[name] = {"sheet": ws.title, "rows": len(data)}
json.dump(index, open(f"{out}/_index.json","w",encoding="utf-8"), ensure_ascii=False, indent=1)
print(len(index), "sheets")
