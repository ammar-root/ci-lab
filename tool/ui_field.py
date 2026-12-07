import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
pat = re.compile(sys.argv[2], re.IGNORECASE)
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    def a(n):
        mm = re.search(n + r'="([^"]*)"', tag)
        return mm.group(1) if mm else ''
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    vals = ' '.join([a('text'), a('content-desc'), a('hint')])
    if a('class').endswith('EditText') or a('class').endswith('AutoCompleteTextView'):
        if pat.search(vals):
            x1, y1, x2, y2 = map(int, b.groups())
            print((x1 + x2) // 2, (y1 + y2) // 2); sys.exit(0)
sys.exit(1)
