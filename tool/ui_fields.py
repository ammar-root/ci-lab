import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
n = 0
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    def a(k):
        mm = re.search(k + r'="([^"]*)"', tag)
        return mm.group(1) if mm else ''
    if not (a('class').endswith('EditText') or a('class').endswith('AutoCompleteTextView')):
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    print(n, b.groups(), 'text=%r' % a('text'), 'hint=%r' % a('hint'), 'desc=%r' % a('content-desc'))
    n += 1
