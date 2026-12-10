class_name Zh
extends RefCounted
## Defilade 简体中文：运行时翻译核心。
## 所有界面文字在显示前经过 Zh.t()：精确匹配 → 忽略大小写 → 格式模板 → 按 BBCode/换行/空格分段。

const CATALOG := "res://Defilade-zh-CN/zh_catalog.json"
const MAX_CACHE := 40000

static var enabled := false
static var log_missing := false
static var missing := {}

static var _exact := {}       # 原文 -> 译文
static var _lower := {}       # 小写原文 -> 译文
static var _tpl: Array = []   # [pattern, out(Array), compiled RegEx or null]
static var _by_word := {}     # 首个单词(小写) -> PackedInt32Array 模板序号
static var _by_anchor := {}   # 以占位符开头的模板：锚点单词 -> 模板序号
static var _cache := {}
static var _lookup_lock := Mutex.new()
static var _letters: RegEx
static var _split_markup: RegEx
static var _split_line: RegEx
static var _sentence: RegEx
static var _split_space: RegEx
static var _word: RegEx
static var _eng_run: RegEx      # 连续 4 个以上的小写英文单词
static var guard_mixed := true
static var _fonts := {}
static var _attached: Array[WeakRef] = []   # 挂了中文回退的字体，退出时要摘下


## 词库位置：res:// 里有就用（独立启动 / macOS），否则用游戏目录里的 Defilade-zh-CN/zh_catalog.json（Steam 直启）
static func catalog_path() -> String:
	if FileAccess.file_exists(CATALOG):
		return CATALOG
	return OS.get_executable_path().get_base_dir().path_join("Defilade-zh-CN/zh_catalog.json")


static func load_catalog() -> bool:
	var path := catalog_path()
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("[zh-CN] 无法读取翻译表 " + path)
		return false
	_exact = data.get("exact", {})
	_lower.clear()
	for k in _exact:
		var lk := String(k).to_lower()
		if not _lower.has(lk):
			_lower[lk] = _exact[k]
	for k in data.get("lower", {}):
		_lower[k] = data["lower"][k]
	_tpl.clear()
	_by_word.clear()
	_by_anchor.clear()
	var i := 0
	for e in data.get("templates", []):
		_tpl.append([String(e[0]), e[1], null])
		var w := String(e[2])
		var bucket: Dictionary = _by_anchor if bool(e[3]) else _by_word
		if not bucket.has(w):
			bucket[w] = PackedInt32Array()
		var arr: PackedInt32Array = bucket[w]
		arr.append(i)
		bucket[w] = arr
		i += 1
	_letters = RegEx.create_from_string("[A-Za-z]")
	_split_line = RegEx.create_from_string("(\\n|\\t)")
	_split_markup = RegEx.create_from_string("(\\[[^\\]\\n]{1,80}\\])")
	_split_space = RegEx.create_from_string("( {2,}| · | \\| | — | -- | / |\\s+[•·|]\\s+)")
	_word = RegEx.create_from_string("[A-Za-z][A-Za-z']*")
	_eng_run = RegEx.create_from_string("\\b[a-z][a-z']+(?: [a-z][a-z']*){3,}\\b")
	_sentence = RegEx.create_from_string("(?<=[.!?])\\s+(?=[A-Z0-9\"(])")
	_cache.clear()
	enabled = true
	return true


## 翻译任意值（String / StringName / 其它），未命中时原样返回。
static func t(v: Variant) -> String:
	var s := str(v) if typeof(v) != TYPE_STRING else (v as String)
	if not enabled or s.length() < 2:
		return s
	# Translation callbacks can run while the game builds scenes on a worker.
	# Lookups also compile templates and update shared dictionaries.
	_lookup_lock.lock()
	var hit = _cache.get(s)
	if hit != null:
		_lookup_lock.unlock()
		return hit
	var r := _tr(s, 0)
	if _cache.size() > MAX_CACHE:
		_cache.clear()
	_cache[s] = r
	if log_missing and r == s and _letters.search(s) != null and not has_cjk(s):
		missing[s] = true
	_lookup_lock.unlock()
	return r


## 只翻出了零碎词、句子主体仍是英文（如 "Hover 偏上 anything and it tells you"）：
## 中英拼凑比原文更难读，这种结果一律不用。
static func _mixed(r: String) -> bool:
	return guard_mixed and has_cjk(r) and _eng_run.search(r) != null


static func _tr(s: String, depth: int) -> String:
	if _letters.search(s) == null:
		return s
	var one = _one(s, depth)
	if one != null:
		return one
	if depth > 6:
		return s
	# 1) 按行
	if s.contains("\n") or s.contains("\t"):
		var r0 := _by_parts(s, _split_line, depth)
		if r0 != s:
			return r0
	# 2) 多个空格、间隔符（每段仍带着自己的 BBCode 标签整体匹配）
	var r2 := _by_parts(s, _split_space, depth)
	if r2 != s:
		return r2
	# 3) 剥开 BBCode 标签逐段翻译
	if s.contains("["):
		var r := _by_parts(s, _split_markup, depth)
		if r != s:
			return r
	# 3) 按句切分（长段落由多个可选子句拼成时）
	if s.length() > 30:
		var parts := _sentence.search_all(s)
		if not parts.is_empty():
			var out := ""
			var pos := 0
			var changed := false
			for m in parts:
				var sent := s.substr(pos, m.get_start() - pos)
				var ts := _tr(sent, depth + 1)
				if _mixed(ts):
					ts = sent
				changed = changed or ts != sent
				out = _glue(out, ts)
				pos = m.get_end()
			var last := s.substr(pos)
			if not last.is_empty():
				var tl := _tr(last, depth + 1)
				if _mixed(tl):
					tl = last
				changed = changed or tl != last
				out = _glue(out, tl)
			if changed:
				return out
	# 4) “前缀: 内容”
	var c := s.find(": ")
	if c > 0 and c < 40:
		var head = _one(s.substr(0, c), depth)
		if head != null:
			var pr: String = head + "：" + _tr(s.substr(c + 2), depth + 1)
			if not _mixed(pr):
				return pr
	return s


## 拼接两句：中文句子之间不留空格，英文之间保留一个空格。
static func _glue(a: String, b: String) -> String:
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	if _is_cjk(a.unicode_at(a.length() - 1)) or _is_cjk(b.unicode_at(0)):
		return a + b
	return a + " " + b


static func _by_parts(s: String, re: RegEx, depth: int) -> String:
	var out := ""
	var pos := 0
	var changed := false
	for m in re.search_all(s):
		if m.get_start() > pos:
			var part := s.substr(pos, m.get_start() - pos)
			var tp := _tr(part, depth + 1)
			changed = changed or tp != part
			out += tp
		out += m.get_string()
		pos = m.get_end()
	if pos == 0:
		return s
	if pos < s.length():
		var part2 := s.substr(pos)
		var tp2 := _tr(part2, depth + 1)
		changed = changed or tp2 != part2
		out += tp2
	return out if changed else s


## 整段匹配（保留首尾空白）：精确 → 小写 → 去掉尾部标点 → 模板。
static func _one(s: String, depth: int) -> Variant:
	var core := s.strip_edges()
	if core.is_empty():
		return null
	var lead := ""
	var tail := ""
	if core.length() != s.length():
		var a := s.find(core)
		lead = s.substr(0, a)
		tail = s.substr(a + core.length())
	var r = _exact.get(core)
	if r == null:
		r = _lower.get(core.to_lower())
	if r == null:
		var last := core.right(1)
		if last in [":", ".", "!", "?", "…"] and core.length() > 2:
			var base := core.left(core.length() - 1)
			var rb = _exact.get(base)
			if rb == null:
				rb = _lower.get(base.to_lower())
			if rb != null:
				var zh_p := {":": "：", ".": "。", "!": "！", "?": "？", "…": "…"}
				r = String(rb) + String(zh_p[last])
	# 模板捕获组会再次进入 _tr，比段落拆分更早执行。
	if r == null and depth < 32:
		r = _template(core, depth)
	if r == null:
		return null
	var rs := String(r)
	if not rs.is_empty():
		const PUNCT := "，。、；：（）！？"
		if lead == " " and PUNCT.contains(rs[0]):
			lead = ""
		if tail == " " and PUNCT.contains(rs[rs.length() - 1]):
			tail = ""
	return lead + rs + tail


static func _template(s: String, depth: int) -> Variant:
	var cands := PackedInt32Array()
	var first := _word.search(s)
	if first == null:
		return null
	if first.get_start() == 0:
		var b = _by_word.get(first.get_string().to_lower())
		if b != null:
			cands.append_array(b)
	for m in _word.search_all(s):
		var b2 = _by_anchor.get(m.get_string().to_lower())
		if b2 != null:
			cands.append_array(b2)
	for i in cands:
		var e: Array = _tpl[i]
		if e[2] == null:
			var rx := RegEx.new()
			if rx.compile(e[0]) != OK:
				e[2] = false
				continue
			e[2] = rx
		if e[2] is bool:
			continue
		var m: RegExMatch = (e[2] as RegEx).search(s)
		if m == null:
			continue
		var out := ""
		for part in e[1]:
			if part is String:
				out += part
			else:
				var g := m.get_string(int(part))
				if _letters.search(g) == null:
					out += g
				else:
					var tg := _tr(g, depth + 1)
					# 嵌入的子句译成中文后，去掉英文拼接时留下的首尾空格
					out += tg.strip_edges() if tg != g and has_cjk(tg) else tg
		if _mixed(out):
			continue
		return out
	return null


## 为界面字体生成按字重匹配的中文回退字体。
static func cjk_fallbacks(weight: int = 400) -> Array[Font]:
	var w := 700 if weight >= 600 else (300 if weight <= 330 else 400)
	if not _fonts.has(w):
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC",
			"Hiragino Sans GB", "Noto Sans CJK SC", "Source Han Sans SC", "WenQuanYi Micro Hei", "SimHei"])
		sf.font_weight = w
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		sf.hinting = TextServer.HINTING_LIGHT
		sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		sf.allow_system_fallback = true
		_fonts[w] = sf
	var out: Array[Font] = [_fonts[w]]
	return out


## 给字体挂上中文回退字体，并记下来以便退出时摘下。
static func attach(f: Font, weight: int = 400) -> void:
	if f == null:
		return
	var fonts := cjk_fallbacks(weight)
	if f.fallbacks == fonts:
		return
	f.fallbacks = fonts
	_attached.append(weakref(f))


## 退出前调用：摘下所有中文回退字体并释放缓存。
## 系统字体必须在文字引擎（TextServer）关闭前析构，否则退出时会崩溃。
static func release() -> void:
	for w in _attached:
		var f := w.get_ref() as Font
		if f != null:
			f.fallbacks = []
	_attached.clear()
	_fonts.clear()
	_lookup_lock.lock()
	_cache.clear()
	_lookup_lock.unlock()


## 中文断行：把文本切成可换行的片段（中文逐字、英文按词、标点黏在前一段）。
## 返回 [{"text": 片段, "space": 前面是否原本有空格}]。
static func pieces(s: String) -> Array:
	const NO_START := "，。！？、；：）》】」』”’…·,.!?;:)]}%"
	var out: Array = []
	var n := s.length()
	var i := 0
	var sp := false
	while i < n:
		var ch := s[i]
		if ch == " ":
			sp = true
			i += 1
			continue
		var tok := ""
		if _is_cjk(s.unicode_at(i)) or NO_START.contains(ch):
			tok = ch
			i += 1
		else:
			var st := i
			while i < n and s[i] != " " and not _is_cjk(s.unicode_at(i)):
				i += 1
			tok = s.substr(st, i - st)
		if not out.is_empty() and not sp and tok.length() == 1 and NO_START.contains(tok):
			out[-1]["text"] += tok
		else:
			out.append({"text": tok, "space": sp and not out.is_empty()})
		sp = false
	return out


## 中英混排自动换行（先翻译，再按片段贪心折行）。
static func wrap(f: Font, s: String, px: int, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	for para in t(s).split("\n"):
		var line := ""
		for p in pieces(para):
			var cand := join(line, p)
			if not line.is_empty() and f.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
				out.append(line)
				line = p["text"]
			else:
				line = cand
		if not line.is_empty():
			out.append(line)
	return out


## 超宽时截断并加省略号（先翻译）。
static func fit(f: Font, s: String, px: int, w: float) -> String:
	var tr_s := t(s)
	if f.get_string_size(tr_s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= w:
		return tr_s
	var cut := tr_s
	while cut.length() > 1 and f.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		cut = cut.left(cut.length() - 1)
	return cut.strip_edges() + "…"


## 字幕逐段弹出用：英文按词；中文按标点和长度切成短语。
static func caption_words(s: String) -> PackedStringArray:
	if not has_cjk(s):
		return s.split(" ", false)
	return phrases(s)


static func valid_caption_chunks(words: Array, chunks: Array) -> bool:
	for chunk in chunks:
		if not chunk is Array or chunk.is_empty():
			return false
		for index in chunk:
			if typeof(index) != TYPE_INT and typeof(index) != TYPE_FLOAT:
				return false
			if index < 0 or index >= words.size() or float(index) != floorf(float(index)):
				return false
			var word = words[int(index)]
			if not word is Dictionary or not word.get("w") is String:
				return false
	return true


const _PUNCT := "，。！？；：、…”’）》」』,.!?;:)"


## 用 ICU 词典分词，返回覆盖整句的词（标点并入前一个词）。
static func words(s: String) -> PackedStringArray:
	var cuts := {0: true, s.length(): true}
	var ts := TextServerManager.get_primary_interface()
	if ts != null and ts.has_feature(TextServer.FEATURE_BREAK_ITERATORS):
		var b := ts.string_get_word_breaks(s, "zh")
		for x in b:
			if x > 0 and x < s.length():
				cuts[x] = true
	else:
		for i in s.length():
			if _is_cjk(s.unicode_at(i)):
				cuts[i] = true
				cuts[i + 1] = true
	var pos := cuts.keys()
	pos.sort()
	var out := PackedStringArray()
	for k in range(pos.size() - 1):
		var w := s.substr(pos[k], pos[k + 1] - pos[k])
		if w.strip_edges().is_empty():
			# 保留西文之间的空格（如“你的 RTS”），挂在前一个词后面
			if not out.is_empty() and not out[out.size() - 1].ends_with(" "):
				out[out.size() - 1] += " "
			continue
		var only_punct := true
		for ch in w.strip_edges():
			if not _PUNCT.contains(ch):
				only_punct = false
				break
		if only_punct and not out.is_empty():
			out[out.size() - 1] = out[out.size() - 1].strip_edges() + w.strip_edges()
		else:
			out.append(w.strip_edges())
	return out


## 不计标点和空格的字数。
static func _vis_len(s: String) -> int:
	var n := 0
	for ch in s:
		if ch != " " and not _PUNCT.contains(ch):
			n += 1
	return n


## 字幕逐段弹出用：把词拼成不超过 8 字的短语，绝不在词中间断开，遇标点断开。
static func phrases(s: String) -> PackedStringArray:
	const MAX := 8
	var ws := words(s)
	# 每个词起到本分句结尾（含）还剩多少字：短尾巴（≤3 字）不单独弹出
	var rest := []
	rest.resize(ws.size())
	var acc := 0
	for k in range(ws.size() - 1, -1, -1):
		if _PUNCT.contains(ws[k].strip_edges().right(1)):
			acc = 0
		acc += _vis_len(ws[k])
		rest[k] = acc
	var out := PackedStringArray()
	var cur := ""
	for k in ws.size():
		var w: String = ws[k]
		if not cur.is_empty() and _vis_len(cur) + _vis_len(w) > MAX and int(rest[k]) > 3:
			out.append(cur.strip_edges())
			cur = ""
		cur += w
		if _PUNCT.contains(cur.strip_edges().right(1)):
			out.append(cur.strip_edges())
			cur = ""
	if not cur.strip_edges().is_empty():
		out.append(cur.strip_edges())
	return out


## 拼接片段：只在原文本来有空格的地方加空格。
static func join(a: String, piece: Dictionary) -> String:
	if a.is_empty():
		return piece["text"]
	return a + (" " if piece["space"] else "") + piece["text"]


static func _is_cjk(c: int) -> bool:
	return (c >= 0x4E00 and c <= 0x9FFF) or (c >= 0x3400 and c <= 0x4DBF) \
		or (c >= 0x3000 and c <= 0x303F) or (c >= 0xFF00 and c <= 0xFFEF) \
		or (c >= 0x2E80 and c <= 0x2FDF) or (c >= 0x20000 and c <= 0x2A6DF)


static func has_cjk(s: String) -> bool:
	for i in s.length():
		if _is_cjk(s.unicode_at(i)):
			return true
	return false


static func save_missing() -> void:
	_lookup_lock.lock()
	var keys := missing.keys()
	_lookup_lock.unlock()
	if keys.is_empty():
		return
	var f := FileAccess.open("user://zh_missing.txt", FileAccess.WRITE)
	if f:
		keys.sort()
		for k in keys:
			f.store_line(String(k).c_escape())
		f.close()
