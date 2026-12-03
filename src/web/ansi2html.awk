# Convert terminal colour codes (SGR: ESC [ ... m) into HTML spans.
# Handles reset, bold, dim, italic, underline, 16/256-colour and RGB colours,
# which covers what glow prints. Text is HTML-escaped.
#
#   awk -f ansi2html.awk readme.ansi > readme.html

function hex(r, g, b) { return sprintf("#%02x%02x%02x", r, g, b) }

function color256(n,    c, r, g, b) {
	if (n < 16) return base[n]
	if (n >= 232) { c = 8 + (n - 232) * 10; return hex(c, c, c) }
	n -= 16
	r = int(n / 36); g = int(n / 6) % 6; b = n % 6
	return hex(r ? r * 40 + 55 : 0, g ? g * 40 + 55 : 0, b ? b * 40 + 55 : 0)
}

function esc(s) {
	gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s)
	return s
}

function reset_attrs() { fg = ""; bg = ""; bold = 0; dim = 0; ital = 0; und = 0 }

# Apply the parameters of one SGR sequence.
function sgr(params,    p, n, i, k) {
	if (params == "") params = "0"
	n = split(params, p, ";")
	for (i = 1; i <= n; i++) {
		k = p[i] + 0
		if (k == 0) reset_attrs()
		else if (k == 1) bold = 1
		else if (k == 2) dim = 1
		else if (k == 3) ital = 1
		else if (k == 4) und = 1
		else if (k == 22) { bold = 0; dim = 0 }
		else if (k == 23) ital = 0
		else if (k == 24) und = 0
		else if (k >= 30 && k <= 37) fg = base[k - 30]
		else if (k >= 90 && k <= 97) fg = base[k - 90 + 8]
		else if (k >= 40 && k <= 47) bg = base[k - 40]
		else if (k >= 100 && k <= 107) bg = base[k - 100 + 8]
		else if (k == 39) fg = ""
		else if (k == 49) bg = ""
		else if ((k == 38 || k == 48) && p[i + 1] == 5) {
			if (k == 38) fg = color256(p[i + 2] + 0); else bg = color256(p[i + 2] + 0)
			i += 2
		} else if ((k == 38 || k == 48) && p[i + 1] == 2) {
			if (k == 38) fg = hex(p[i + 2], p[i + 3], p[i + 4]); else bg = hex(p[i + 2], p[i + 3], p[i + 4])
			i += 4
		}
	}
}

function open_span(    st) {
	st = ""
	if (fg != "") st = st "color:" fg ";"
	if (bg != "") st = st "background:" bg ";"
	if (bold) st = st "font-weight:bold;"
	if (dim) st = st "opacity:.7;"
	if (ital) st = st "font-style:italic;"
	if (und) st = st "text-decoration:underline;"
	if (st == "") return ""
	return "<span style=\"" st "\">"
}

BEGIN {
	split("000000 cd3131 0dbc79 e5e510 2472c8 bc3fbc 11a8cd e5e5e5 666666 f14c4c 23d18b f5f543 3b8eea d670d6 29b8db ffffff", b16, " ")
	for (i = 0; i < 16; i++) base[i] = "#" b16[i + 1]
	ESC = sprintf("%c", 27)
	reset_attrs()
}

{
	line = $0
	# A style still active from the previous line continues on this one.
	cur = open_span()
	out = cur
	while ((s = index(line, ESC "[")) > 0) {
		out = out esc(substr(line, 1, s - 1))
		line = substr(line, s + 2)
		e = match(line, /^[0-9;]*[A-Za-z]/)
		if (!e) break
		seq = substr(line, 1, RLENGTH)
		line = substr(line, RLENGTH + 1)
		if (substr(seq, length(seq)) != "m") continue
		if (cur != "") out = out "</span>"
		sgr(substr(seq, 1, length(seq) - 1))
		cur = open_span()
		out = out cur
	}
	out = out esc(line)
	if (cur != "") out = out "</span>"
	print out
}
