#!/usr/bin/env python3
import argparse
import os
import struct
import sys
import time

SECTOR, CLUSTER, REC = 1024, 4096, 32
DIR_SLOTS = CLUSTER // REC          # 128 записей, слот 0 занят ссылкой '^'
FAT_FREE, FAT_EOC, FAT_BAD = 0x00000000, 0xFFFFFFFF, 0xFFFFFFFE
A_RO, A_SYS, A_HIDE, A_DIR = 0x01, 0x02, 0x04, 0x10
SIG = b'\xB0\x07\xAB\x1E'
FSID = b'\x9B\x01\x00\x00'
BAD_CHARS = '\\/^*?.'


def parse_size(text):
    t, mul = text.strip().upper(), 1
    if t.endswith('K'):
        mul, t = 1024, t[:-1]
    elif t.endswith('M'):
        mul, t = 1024 ** 2, t[:-1]
    elif t.endswith('G'):
        mul, t = 1024 ** 3, t[:-1]
    return int(t) * mul


def split_name(part):
    base, dot, ext = part.rpartition('.')
    if not dot:
        base, ext = part, ''
    return base, ext


def name84_strict(part):
    base, ext = split_name(part)
    if not base or len(base) > 8 or len(ext) > 4:
        raise ValueError("имя не влезает в 8.3: %r (можно --shorten)" % part)
    for ch in base + ext:
        if not (33 <= ord(ch) <= 126) or ch in BAD_CHARS:
            raise ValueError("недопустимый символ в имени: %r (можно --shorten)" % part)
    return base.ljust(8).encode('ascii'), ext.ljust(4).encode('ascii')


def name84_mangle(part, taken):
    base, ext = split_name(part)
    clean = lambda s: ''.join(c for c in s
                              if 33 <= ord(c) <= 126 and c not in BAD_CHARS)
    base, ext = clean(base) or 'FILE', clean(ext)[:4]
    stem = base[:8]
    for n in range(100):
        b = stem
        if n:
            suf = '~%d' % n
            b = stem[:8 - len(suf)] + suf
        key = (b.ljust(8).encode('ascii'), ext.ljust(4).encode('ascii'))
        if key not in taken:
            return key
    raise ValueError("не удалось подобрать 8.3-имя для %r" % part)


def record(n8, e4, start, ncl, attr, stamp):
    r = bytearray(REC)
    r[0:8], r[8:12] = n8, e4
    struct.pack_into('>I', r, 12, start)
    struct.pack_into('>I', r, 16, ncl)
    struct.pack_into('>I', r, 20, stamp)
    struct.pack_into('>I', r, 24, stamp)
    r[31] = attr
    return bytes(r)


class Node:
    def __init__(self, name, is_dir, path):
        self.name = name
        self.is_dir = is_dir
        self.path = path
        self.children = {}      # (n8, e4) -> Node
        self.blob = b''
        self.n8 = self.e4 = None
        self.cluster = 0
        self.ncl = 0
        self.attr = 0


def insert(root, path, blob=None, is_dir=False, shorten=False, attr=0):
    parts = [p for p in path.replace('\\', '/').split('/') if p not in ('', '.')]
    if not parts:
        raise ValueError("пустой путь в спецификации")
    node = root
    for i, part in enumerate(parts):
        last = (i == len(parts) - 1)
        want_dir = True if not last else is_dir
        taken = set(node.children.keys())
        key = name84_mangle(part, taken) if shorten else name84_strict(part)
        kid = node.children.get(key)
        if kid is None:
            sub = (node.path + '/' + part).lstrip('/')
            kid = Node(part, want_dir, sub)
            kid.n8, kid.e4 = key
            node.children[key] = kid
        elif kid.is_dir != want_dir:
            raise ValueError("конфликт файл/каталог: %r" % path)
        elif last and not is_dir:
            raise ValueError("дубликат имени: %r" % path)
        node = kid
    if not is_dir:
        node.blob = blob or b''
        node.attr = attr
    return node


def walk_folder(root, folder, shorten, include_hidden):
    folder = os.path.abspath(folder)
    if not os.path.isdir(folder):
        raise ValueError("нет такой папки: %s" % folder)
    for dirpath, dirnames, filenames in os.walk(folder):
        dirnames.sort()
        filenames.sort()
        if not include_hidden:
            dirnames[:] = [d for d in dirnames if not d.startswith('.')]
            filenames = [f for f in filenames if not f.startswith('.')]
        rel = os.path.relpath(dirpath, folder).replace('\\', '/')
        rel = '' if rel == '.' else rel + '/'
        for d in dirnames:
            insert(root, rel + d, is_dir=True, shorten=shorten)
        for f in filenames:
            with open(os.path.join(dirpath, f), 'rb') as fh:
                blob = fh.read()
            insert(root, rel + f, blob=blob, shorten=shorten)


def kids_sorted(node):
    return sorted(node.children.values(),
                  key=lambda n: (not n.is_dir, n.name.lower()))


def build(size, root, stamp):
    if size % CLUSTER:
        raise ValueError("размер должен быть кратен 4096")
    total = size // CLUSTER
    fatcl = (total + 1023) // 1024
    rootcl, first = fatcl + 2, fatcl + 3
    if first + 2 >= total:
        raise ValueError("диск слишком мал")

    img = bytearray(size)
    img[0:8] = SIG + FSID

    fat = [FAT_FREE] * (fatcl * 1024)
    for c in range(total, len(fat)):
        fat[c] = FAT_BAD
    fat[0] = fat[1] = FAT_BAD
    for c in range(2, 2 + fatcl):
        fat[c] = FAT_BAD
    fat[rootcl] = FAT_EOC

    cursor = [first]

    def alloc(n):
        s = cursor[0]
        if s + n > total:
            raise ValueError("диск переполнен: нужно ещё %d кластеров, "
                             "свободно %d" % (n, total - s))
        for i in range(n):
            fat[s + i] = (s + i + 1) if i + 1 < n else FAT_EOC
        cursor[0] = s + n
        return s

    order = []
    stack = [(root, None)]
    while stack:
        node, parent = stack.pop()
        order.append((node, parent))
        for kid in reversed(kids_sorted(node)):
            stack.append((kid, node))

    root.cluster, root.ncl = rootcl, 1
    ndirs = nfiles = 0
    for node, parent in order:
        if node is root:
            continue
        if node.is_dir:
            node.cluster, node.ncl = alloc(1), 1
            ndirs += 1
        else:
            node.ncl = max(1, (len(node.blob) + CLUSTER - 1) // CLUSTER)
            node.cluster = alloc(node.ncl)
            nfiles += 1

    for node, parent in order:
        if node.is_dir:
            buf = bytearray(CLUSTER)
            pcl = parent.cluster if parent is not None else rootcl
            buf[0:REC] = record(b'^'.ljust(8), b'    ', pcl, 1, A_DIR, stamp)
            slot = 1
            for kid in kids_sorted(node):
                if slot >= DIR_SLOTS:
                    raise ValueError("каталог %r заполнен (максимум 127 записей)"
                                     % (node.path or '/'))
                a = A_DIR if kid.is_dir else kid.attr
                buf[slot * REC:(slot + 1) * REC] = record(
                    kid.n8, kid.e4, kid.cluster, kid.ncl, a, stamp)
                slot += 1
            off = node.cluster * CLUSTER
            img[off:off + CLUSTER] = buf
        else:
            off = node.cluster * CLUSTER
            img[off:off + len(node.blob)] = node.blob

    fatb = b''.join(struct.pack('>I', v) for v in fat)
    img[2 * CLUSTER:2 * CLUSTER + len(fatb)] = fatb
    stats = dict(dirs=ndirs, files=nfiles, used=cursor[0] - first,
                 free=total - cursor[0])
    return img, total, fatcl, rootcl, first, stats


def list_image(path):
    with open(path, 'rb') as fh:
        blob = fh.read()
    if len(blob) % CLUSTER:
        print("Предупреждение: размер не кратен 4096", file=sys.stderr)
    total = len(blob) // CLUSTER
    fatcl = (total + 1023) // 1024
    rootcl = fatcl + 2
    boot = "есть код загрузки" if blob[8:12] != b'\x00\x00\x00\x00' else "data-диск"
    print("size=%d  clusters=%d  fat=%d  root=%d  data_from=%d  [%s]"
          % (len(blob), total, fatcl, rootcl, fatcl + 3, boot))
    if blob[0:4] != SIG:
        print("Сигнатура B007AB1E отсутствует — 48-DOS диск не опознает")
    seen = set()

    def walk(cl, prefix):
        if cl in seen or cl >= total:
            return
        seen.add(cl)
        base = cl * CLUSTER
        for i in range(DIR_SLOTS):
            r = blob[base + i * REC: base + (i + 1) * REC]
            if r[0] == 0:
                continue
            nm = r[0:8].decode('ascii', 'replace').rstrip()
            ex = r[8:12].decode('ascii', 'replace').rstrip()
            if nm == '^':
                continue
            st = struct.unpack_from('>I', r, 12)[0]
            nc = struct.unpack_from('>I', r, 16)[0]
            at = r[31]
            full = prefix + nm + ('.' + ex if ex else '')
            print("%-40s start=%-6d clusters=%-5d attr=%02X%s"
                  % (full, st, nc, at, "  <DIR>" if at & A_DIR else ""))
            if at & A_DIR:
                walk(st, full + '/')

    walk(rootcl, '')
    print("(размер в кластерах: DWFS не хранит точную длину в байтах)")


def main():
    ap = argparse.ArgumentParser(
        description="DWFS data-disk builder для 48-DOS",
        epilog="примеры:\n"
               "  mkdwfs.py disk.img --dir build\n"
               "  mkdwfs.py disk.img hello.hef=hello.bin sub/calc.hef=calc.bin\n"
               "  mkdwfs.py --list disk.img\n",
        formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('out', nargs='?', help="выходной образ .img")
    ap.add_argument('files', nargs='*',
                    help="NAME[=LOCAL], DIR/NAME[=LOCAL], DIR/ (пустой каталог)")
    ap.add_argument('--dir', metavar='FOLDER',
                    help="взять всё содержимое папки рекурсивно")
    ap.add_argument('--size', default='16M', help="размер диска (по умолчанию 16M)")
    ap.add_argument('--shorten', action='store_true',
                    help="автоматически ужимать имена в 8.3 (~1, ~2 ...)")
    ap.add_argument('--all', action='store_true',
                    help="включать скрытые файлы (имена на точку)")
    ap.add_argument('--ro', action='store_true',
                    help="пометить все файлы атрибутом read-only")
    ap.add_argument('--list', metavar='IMAGE', help="показать содержимое образа")
    a = ap.parse_args()

    if a.list:
        list_image(a.list)
        return
    if not a.out:
        ap.error("нужно имя выходного образа")
    if not a.dir and not a.files:
        ap.error("укажи --dir FOLDER или список файлов")

    root = Node('', True, '')
    try:
        if a.dir:
            walk_folder(root, a.dir, a.shorten, a.all)
        for s in a.files:
            name, eq, local = s.partition('=')
            name = name.replace('\\', '/')
            if name.endswith('/'):
                insert(root, name, is_dir=True, shorten=a.shorten)
                continue
            src = local if eq else name
            with open(src, 'rb') as fh:
                blob = fh.read()
            insert(root, name, blob=blob, shorten=a.shorten,
                   attr=A_RO if a.ro else 0)
        stamp = int(time.time()) & 0xFFFFFFFF
        img, total, fatcl, rootcl, first, st = build(parse_size(a.size), root, stamp)
        with open(a.out, 'wb') as fh:
            fh.write(img)
    except (ValueError, OSError) as e:
        print("Ошибка: %s" % e, file=sys.stderr)
        sys.exit(1)

    print("%s: %d байт, %d кластеров" % (a.out, len(img), total))
    print("FAT 2..%d, корень %d, данные с %d" % (2 + fatcl - 1, rootcl, first))
    print("каталогов %d, файлов %d, занято %d кластеров, свободно %d"
          % (st['dirs'], st['files'], st['used'], st['free']))


if __name__ == '__main__':
    main()