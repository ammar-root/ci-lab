import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
want = int(sys.argv[2]); n = 0
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    if 'EditText' not in tag and 'AutoCompleteTextView' not in tag:
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    if n == want:
        x1, y1, x2, y2 = map(int, b.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2); sys.exit(0)
    n += 1
sys.exit(1)
