import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    def a(n):
        mm = re.search(n + r'="([^"]*)"', tag)
        return mm.group(1) if mm else ''
    t = (a('text') or a('content-desc')).strip()
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if t and b:
        print('%s | [%s,%s][%s,%s]' % ((t,) + b.groups()))
