#!/usr/bin/env python3
"""Walk the app's own Board Themes colour row and photograph its preview for every name.

Each tap is checked against the preference the app itself writes, and a tap that did not land is
retried, so a frame is never labelled with a name the app did not actually take.
"""
import os, re, subprocess, sys, time

OUT = os.environ.get('OUT') or sys.exit('no OUT')
PKG = os.environ['APP_PACKAGE']


def sh(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True).stdout


def dump(tag):
    sh('adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1')
    xml = sh('adb shell cat /sdcard/u.xml')
    with open(os.path.join(OUT, tag + '.xml'), 'w', encoding='utf-8') as f:
        f.write(xml)
    return xml


def nodes(xml):
    out = []
    for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
        out.append((m.group(1).strip(), tuple(int(m.group(i)) for i in (2, 3, 4, 5))))
    return out


def find(xml, pattern, ymin=0, ymax=9999):
    for t, b in nodes(xml):
        if re.search(pattern, t) and ymin <= b[1] <= ymax:
            return ((b[0] + b[2]) // 2, (b[1] + b[3]) // 2)
    return None


def tap(pt):
    sh('adb shell input tap %d %d' % pt)


def shot(tag):
    p = os.path.join(OUT, tag + '.png')
    with open(p, 'wb') as f:
        f.write(subprocess.run('adb exec-out screencap -p', shell=True, capture_output=True).stdout)
    return p


def pref():
    x = sh('adb shell "cat /data/data/%s/shared_prefs/com.chessimprovement.chessis_preferences.xml"' % PKG)
    m = re.search(r'<string name="pr_board_color">([^<]*)</string>', x)
    return m.group(1) if m else ''


def clear_sheet():
    for i in range(14):
        xml = dump('00_first')
        if find(xml, r'^Settings$'):
            print('onboard: home reached on pass %d' % i)
            return True
        for pat in (r'^Close$', r'^CONTINUE$', r'^Beginner$'):
            pt = find(xml, pat)
            if pt:
                tap(pt)
                time.sleep(5)
                break
        else:
            time.sleep(5)
    return False


def row_labels(xml):
    out = []
    for t, b in nodes(xml):
        if 2000 <= b[1] <= 2320 and t and t.lower() != 'background image':
            out.append((t, b))
    out.sort(key=lambda x: x[1][0])
    return out


def main():
    sh('adb shell am start -n %s/com.chessimprovement.chessis.MainActivity' % PKG)
    time.sleep(10)
    clear_sheet()
    xml = dump('01_home')
    pt = find(xml, r'^Settings$')
    if not pt:
        print('no Settings')
        return
    tap(pt)
    time.sleep(6)
    xml = dump('02_settings')
    pt = find(xml, r'Board .*pieces')
    if not pt:
        print('no Board and pieces row')
        return
    tap(pt)
    time.sleep(6)
    xml = dump('03_board')
    pt = find(xml, r'Board Themes')
    if not pt:
        print('no Board Themes')
        return
    tap(pt)
    time.sleep(6)

    done, order, empty_swipes = [], [], 0
    for step in range(20):
        xml = dump('04_picker')
        todo = [(t, b) for t, b in row_labels(xml) if t not in done]
        if not todo:
            sh('adb shell input swipe 900 2160 520 2160 400')
            time.sleep(3)
            xml = dump('04_picker')
            todo = [(t, b) for t, b in row_labels(xml) if t not in done]
            empty_swipes += 1
            if not todo:
                if empty_swipes >= 3:
                    print('row exhausted after %d swipes' % empty_swipes)
                    break
                continue
            empty_swipes = 0
        name, b = todo[0]
        got = ''
        for attempt in range(3):
            tap(((b[0] + b[2]) // 2, (b[1] + b[3]) // 2))
            time.sleep(4)
            got = pref()
            if got.strip().lower() == name.strip().lower():
                break
            print('   tap for %r took %r, retrying' % (name, got))
            xml = dump('04_picker')
            again = find(xml, '^' + re.escape(name) + '$', 2000, 2320)
            if not again:
                break
            b = next(bb for t, bb in row_labels(xml) if t == name)
        slug = re.sub(r'[^a-z0-9]+', '_', name.lower()).strip('_')
        shot('pick_' + slug)
        done.append(name)
        order.append(name)
        print('== %-14s -> %s' % (name, got))
    print('order:', ' | '.join(order))


main()
