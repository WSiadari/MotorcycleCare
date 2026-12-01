"""Checks docs/diagrams/MotorcycleCare.drawio after an edit.

Always: the XML parses; on every page cell ids are unique, every cell's parent exists, and every edge has
both ends (a source/target cell that exists, or an explicit point).

With a baseline (the same file before the edit, e.g. `git show HEAD:docs/diagrams/MotorcycleCare.drawio`):
no cell id of the baseline is gone; shapes that are new do not overlap other shapes (containers, frames,
lifelines, text and labels excepted); new or changed edges do not run through a shape other than their
own ends (straight segments between the exit point, the waypoints and the entry point, as draw.io draws
them, with orthogonal routing approximated).

Usage:
    python tools/diagrams/check_drawio.py [--baseline OLD.drawio] [path]
Exits with 1 when a check fails.
"""
import argparse
import os
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
DEFAULT = os.path.join(ROOT, 'docs', 'diagrams', 'MotorcycleCare.drawio')

# shapes that other shapes may sit on or inside
CONTAINER_HINTS = ('swimlane', 'umlLifeline', 'umlFrame', 'text;', 'edgeLabel', 'line;', 'shape=note')


def pages(path):
    root = ET.parse(path).getroot()
    out = {}
    for d in root.iter('diagram'):
        cells = list(d.iter('mxCell'))
        out[d.get('name')] = cells
    return out


def style(c):
    return dict(kv.split('=', 1) for kv in (c.get('style') or '').split(';') if '=' in kv)


def box(cells, c):
    g = c.find('mxGeometry')
    if g is None or g.get('relative') == '1':
        return None
    x, y = float(g.get('x', 0)), float(g.get('y', 0))
    w, h = float(g.get('width', 0)), float(g.get('height', 0))
    p = cells.get(c.get('parent'))
    if p is not None and p.get('vertex') == '1':
        pb = box(cells, p)
        if pb:
            x, y = x + pb[0], y + pb[1]
    return x, y, w, h


def is_container(c, b, page_area):
    st = c.get('style') or ''
    if any(h in st for h in CONTAINER_HINTS) or st.startswith('text'):
        return True
    return b[2] * b[3] > 0.2 * page_area  # a system boundary or a title band


def overlap(a, b, pad=1.0):
    return a[0] + pad < b[0] + b[2] and b[0] + pad < a[0] + a[2] and a[1] + pad < b[1] + b[3] and b[1] + pad < a[1] + a[3]


def polyline(cells, c):
    """Points of an edge: exit point, waypoints, entry point (orthogonal routing approximated)."""
    st = style(c)
    g = c.find('mxGeometry')
    pts = [(float(p.get('x', 0)), float(p.get('y', 0))) for a in g.findall('Array') for p in a.findall('mxPoint')]

    def end(cid, kx, ky, as_):
        cell = cells.get(cid) if cid else None
        b = box(cells, cell) if cell is not None else None
        if b:
            if kx in st and ky in st:
                return b[0] + b[2] * float(st[kx]), b[1] + b[3] * float(st[ky])
            return b[0] + b[2] / 2, b[1] + b[3] / 2
        p = g.find("mxPoint[@as='%s']" % as_)
        return (float(p.get('x')), float(p.get('y'))) if p is not None else None

    a = end(c.get('source'), 'exitX', 'exitY', 'sourcePoint')
    b = end(c.get('target'), 'entryX', 'entryY', 'targetPoint')
    if a is None or b is None:
        return []
    chain = [a] + pts + [b]
    if 'orthogonal' in st.get('edgeStyle', ''):
        out = [chain[0]]
        for q in chain[1:]:
            p = out[-1]
            if p[0] != q[0] and p[1] != q[1]:
                out.append((q[0], p[1]) if abs(q[0] - p[0]) >= abs(q[1] - p[1]) else (p[0], q[1]))
            out.append(q)
        chain = out
    return chain


def seg_hits_ellipse(p, q, b, shrink=3.0):
    """Segment p-q passes through the inside of the ellipse in box b (shrunk a little)."""
    cx, cy = b[0] + b[2] / 2, b[1] + b[3] / 2
    rx, ry = b[2] / 2 - shrink, b[3] / 2 - shrink
    if rx <= 0 or ry <= 0:
        return False
    n = max(2, int(max(abs(q[0] - p[0]), abs(q[1] - p[1])) / 2))
    for k in range(n + 1):
        x = p[0] + (q[0] - p[0]) * k / n
        y = p[1] + (q[1] - p[1]) * k / n
        if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 < 1:
            return True
    return False


def seg_hits_box(p, q, b, shrink=3.0):
    """Segment p-q passes through the inside of box b (shrunk, so touching an edge does not count)."""
    x0, y0, x1, y1 = b[0] + shrink, b[1] + shrink, b[0] + b[2] - shrink, b[1] + b[3] - shrink
    if x1 <= x0 or y1 <= y0:
        return False
    # Liang-Barsky clipping
    dx, dy = q[0] - p[0], q[1] - p[1]
    t0, t1 = 0.0, 1.0
    for pv, qv in ((-dx, p[0] - x0), (dx, x1 - p[0]), (-dy, p[1] - y0), (dy, y1 - p[1])):
        if pv == 0:
            if qv < 0:
                return False
        else:
            t = qv / pv
            if pv < 0:
                t0 = max(t0, t)
            else:
                t1 = min(t1, t)
    return t0 < t1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('path', nargs='?', default=DEFAULT)
    ap.add_argument('--baseline')
    args = ap.parse_args()
    problems = []
    now = pages(args.path)
    base = pages(args.baseline) if args.baseline else None
    for name, cell_list in now.items():
        ids = [c.get('id') for c in cell_list]
        dup = {i for i in ids if ids.count(i) > 1}
        if dup:
            problems.append('%s: duplicate ids %s' % (name, sorted(dup)))
        cells = {c.get('id'): c for c in cell_list}
        for c in cell_list:
            p = c.get('parent')
            if p is not None and p not in cells:
                problems.append('%s: %s has a missing parent %s' % (name, c.get('id'), p))
            if c.get('edge') == '1':
                g = c.find('mxGeometry')
                for end, as_ in (('source', 'sourcePoint'), ('target', 'targetPoint')):
                    ref = c.get(end)
                    has_point = g is not None and g.find("mxPoint[@as='%s']" % as_) is not None
                    if ref is None and not has_point:
                        problems.append('%s: edge %s has no %s' % (name, c.get('id'), end))
                    elif ref is not None and ref not in cells:
                        problems.append('%s: edge %s points to a missing %s %s' % (name, c.get('id'), end, ref))
        if base is None:
            continue
        old = {c.get('id'): c for c in base.get(name, [])}
        gone = set(old) - set(cells)
        if gone:
            problems.append('%s: cells removed %s' % (name, sorted(gone)))
        vboxes = {c.get('id'): box(cells, c) for c in cell_list if c.get('vertex') == '1'}
        vboxes = {k: v for k, v in vboxes.items() if v and v[2] > 0 and v[3] > 0}
        area = max((b[0] + b[2]) for b in vboxes.values()) * max((b[1] + b[3]) for b in vboxes.values())
        solid = {k: v for k, v in vboxes.items() if not is_container(cells[k], v, area)}
        new = [k for k in solid if k not in old]
        for k in new:
            for o, ob in solid.items():
                if o != k and overlap(solid[k], ob):
                    problems.append('%s: new shape %s overlaps %s' % (name, k, o))
        for c in cell_list:
            if c.get('edge') != '1':
                continue
            cid = c.get('id')
            if cid in old and ET.tostring(old[cid]) == ET.tostring(c):
                continue  # unchanged edge
            chain = polyline(cells, c)
            for o, ob in solid.items():
                if o in (c.get('source'), c.get('target')):
                    continue
                hit = seg_hits_ellipse if 'ellipse' in (cells[o].get('style') or '') else seg_hits_box
                if any(hit(p, q, ob) for p, q in zip(chain, chain[1:])):
                    problems.append('%s: edge %s runs through %s' % (name, cid, o))
    for p in problems:
        print(p)
    print('%d page(s) checked, %d problem(s)' % (len(now), len(problems)))
    sys.exit(1 if problems else 0)


if __name__ == '__main__':
    main()
