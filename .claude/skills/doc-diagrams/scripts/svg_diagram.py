"""檢查照 rules.md 結構約定手寫的 SVG。

用法：svg_diagram.py lint <svg>…
每個問題一行「<代碼> <元素 id> <說明>」。exit 0 沒問題、1 有問題、2 用法錯誤或讀不到檔。
"""
import re
import sys
import unicodedata
from itertools import combinations
from xml.parsers import expat

SVG_ROOT = "http://www.w3.org/2000/svg|svg"
NODE_TEXT_PADDING = 8
LABEL_TEXT_PADDING = 4
FONT_MIN, FONT_MAX = 11, 13
SVG_DEFAULT_FONT_SIZE = 16
GRID = 4
FORBIDDEN = ("script", "style", "foreignObject")
STRUCTURE_CLASSES = ("node", "group", "edge", "label")
PATH_TOKEN = re.compile(r"[MLHV]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


class Element:
    def __init__(self, qualified_tag, attrs, line, parent):
        self.qualified_tag = qualified_tag
        self.tag = qualified_tag.rpartition("|")[2]
        self.attrs = attrs
        self.line = line
        self.parent = parent
        self.children = []

    def own(self, name):
        for declaration in self.attrs.get("style", "").split(";"):
            key, _, value = declaration.partition(":")
            if key.strip() == name:
                return value.strip()
        return self.attrs.get(name)

    def inherited(self, name):
        element = self
        while element is not None:
            value = element.own(name)
            if value is not None:
                return value
            element = element.parent
        return None

    def walk(self):
        yield self
        for child in self.children:
            if isinstance(child, Element):
                yield from child.walk()

    def ancestors(self):
        element = self.parent
        while element is not None:
            yield element
            element = element.parent

    def find(self, tag):
        return [e for e in self.walk() if e.tag == tag]

    @property
    def classes(self):
        return self.attrs.get("class", "").split()

    @property
    def name(self):
        return self.attrs.get("id") or f"第{self.line}行"


class Box:
    def __init__(self, x, y, width, height):
        self.values = (x, y, width, height)
        self.left, self.top = x, y
        self.right, self.bottom = x + width, y + height

    def overlaps(self, other):
        return (self.left < other.right and other.left < self.right
                and self.top < other.bottom and other.top < self.bottom)

    def contains(self, other):
        return (self.has_point((other.left, other.top))
                and self.has_point((other.right, other.bottom)))

    def has_point(self, point):
        x, y = point
        return self.left <= x <= self.right and self.top <= y <= self.bottom

    def has_on_frame(self, point):
        x, y = point
        return self.has_point(point) and (x in (self.left, self.right) or y in (self.top, self.bottom))

    def crossed_by(self, start, end):
        """水平或垂直線段有沒有經過框的內部；貼著框線不算。"""
        return (min(start[0], end[0]) < self.right and max(start[0], end[0]) > self.left
                and min(start[1], end[1]) < self.bottom and max(start[1], end[1]) > self.top)


def parse(data):
    root = None
    current = None
    parser = expat.ParserCreate(namespace_separator="|")
    parser.buffer_text = True

    def start(tag, attrs):
        nonlocal root, current
        element = Element(tag, attrs, parser.CurrentLineNumber, current)
        if current is None:
            root = element
        else:
            current.children.append(element)
        current = element

    def end(_tag):
        nonlocal current
        current = current.parent

    def text(content):
        if current is not None:
            current.children.append(content)

    parser.StartElementHandler = start
    parser.EndElementHandler = end
    parser.CharacterDataHandler = text
    parser.Parse(data, True)
    return root


def number(value):
    """「13」或「13px」→ 13.0；其他單位或寫法 → None。"""
    match = re.fullmatch(r"\s*([-+]?(?:\d+\.?\d*|\.\d+))(?:px)?\s*", value or "")
    return float(match.group(1)) if match else None


def rect_box(rect):
    values = [number(rect.own(name) or default)
              for name, default in (("x", "0"), ("y", "0"), ("width", ""), ("height", ""))]
    return None if None in values else Box(*values)


def view_box(root):
    parts = [number(p) for p in re.split(r"[\s,]+", root.attrs.get("viewBox", "").strip())]
    if len(parts) != 4 or None in parts or parts[2] <= 0 or parts[3] <= 0:
        return None
    return Box(*parts)


def path_points(d):
    """回傳折線的點；用了 M／L／H／V 絕對指令以外的寫法 → None。"""
    if re.sub(r"[\s,]+", "", PATH_TOKEN.sub("", d)):
        return None
    points = []
    command = None
    numbers = []

    def flush():
        if command is None:
            return not numbers
        if command != "M" and not points:
            return False
        if command in "ML":
            if not numbers or len(numbers) % 2 or (command == "M" and points):
                return False
            points.extend(zip(numbers[::2], numbers[1::2]))
            return True
        if not numbers:
            return False
        for value in numbers:
            x, y = points[-1]
            points.append((value, y) if command == "H" else (x, value))
        return True

    for token in PATH_TOKEN.findall(d):
        if token in "MLHV":
            if not flush():
                return None
            command, numbers = token, []
        else:
            numbers.append(float(token))
    return points if flush() and len(points) > 1 else None


def char_em(char):
    return 1.0 if unicodedata.east_asian_width(char) in "WFA" else 0.6


def text_lines(text):
    """把 <text> 拆成 (x, text-anchor, 估算寬度)；帶 x 的 <tspan> 另起一行。

    連續空白算一個、行首行尾的不算，跟瀏覽器的預設一致。
    """
    lines = []

    def visit(element):
        if element is text or element.own("x") is not None:
            x = number((element.own("x") or "0").replace(",", " ").split()[0])
            lines.append((x, element.inherited("text-anchor") or "start", []))
        size = number(element.inherited("font-size")) or SVG_DEFAULT_FONT_SIZE
        for child in element.children:
            if isinstance(child, Element):
                visit(child)
                continue
            chars = lines[-1][2]
            for char in re.sub(r"\s+", " ", child):
                if char != " " or (chars and chars[-1][0] != " "):
                    chars.append((char, size * char_em(char)))

    visit(text)
    for x, anchor, chars in lines:
        if chars and chars[-1][0] == " ":
            chars.pop()
        if chars:
            yield x, anchor, sum(width for _, width in chars)


def lint_text(element, box, padding):
    for text in element.find("text"):
        for x, anchor, width in text_lines(text):
            if x is None:
                yield "E-STRUCTURE", element.name, "文字的 x 要是數字，不能用百分比或其他單位"
                continue
            left = x - {"middle": width / 2, "end": width}.get(anchor, 0)
            if left < box.left + padding or left + width > box.right - padding:
                yield ("E-TEXT-OVERFLOW", element.name,
                       f"文字估算寬 {width:g}，左右各留 {padding} 放不進寬 {box.values[2]:g} 的框")


def lint_fonts(root):
    for element in root.walk():
        value = element.own("font-size")
        if value is None:
            if element.tag == "text" and element.inherited("font-size") is None:
                yield "E-FONT-SIZE", element.name, f"沒有指定 font-size，會用預設的 {SVG_DEFAULT_FONT_SIZE}px"
            continue
        size = number(value)
        if size is None or not FONT_MIN <= size <= FONT_MAX:
            yield "E-FONT-SIZE", element.name, f"font-size {value} 不在 {FONT_MIN}–{FONT_MAX}"


def has_transform(element):
    return any(e.own("transform") is not None
               for e in [*element.walk(), *element.ancestors()])


def framed(elements):
    """有恰好一個 <rect> 的元素配上它的框；其他的當成結構錯誤。"""
    boxes, problems = [], []
    for element in elements:
        rects = element.find("rect")
        box = rect_box(rects[0]) if len(rects) == 1 else None
        if box is None:
            problems.append(("E-STRUCTURE", element.name, f"要恰好一個有 x、y、寬、高數值的 <rect>，現在有 {len(rects)} 個"))
        else:
            boxes.append((element, box))
    return boxes, problems


def lint_edge(edge, nodes, canvas, check_ends):
    if edge.inherited("marker-end") in (None, "none"):
        yield "E-NO-MARKER", edge.name, "線沒有 marker-end 箭頭"
    points = path_points(edge.attrs.get("d", ""))
    if points is None:
        yield "E-PATH-SYNTAX", edge.name, "d 只能用一筆 M 加絕對指令 L／H／V"
        return
    if canvas is not None and not all(map(canvas.has_point, points)):
        yield "E-OUTSIDE", edge.name, "線超出 viewBox"
    segments = list(zip(points, points[1:]))
    if any(a[0] != b[0] and a[1] != b[1] for a, b in segments):
        yield "E-DIAGONAL", edge.name, "有斜線段，改成水平與垂直"
        return
    for node, box in nodes:
        if any(box.crossed_by(a, b) for a, b in segments):
            yield "E-EDGE-CROSS", edge.name, f"{node.name} 線穿過這個節點內部"
    if check_ends:
        for point in (points[0], points[-1]):
            if not any(box.has_on_frame(point) for _, box in nodes):
                yield "E-EDGE-END", edge.name, f"端點 {point[0]:g},{point[1]:g} 沒有落在任何節點的框線上"


def lint(root):
    if root.qualified_tag != SVG_ROOT:
        yield "E-XML", root.name, "根元素要是 <svg xmlns=\"http://www.w3.org/2000/svg\">，否則 <img> 顯示不出來"
    for element in root.walk():
        if element.tag in FORBIDDEN:
            yield "E-FORBIDDEN", element.name, f"不能用 <{element.tag}>"
    yield from lint_fonts(root)

    canvas = view_box(root)
    if canvas is None:
        yield "E-VIEWBOX", root.name, "根 <svg> 沒有有效的 viewBox"

    by_class = {name: [e for e in root.walk() if name in e.classes] for name in STRUCTURE_CLASSES}
    if not by_class["node"]:
        yield "E-STRUCTURE", root.name, "沒有任何 class=\"node\" 的節點，照 rules.md 的結構約定寫才檢查得到"

    for element in (e for name in STRUCTURE_CLASSES for e in by_class[name]):
        if has_transform(element):
            yield "E-TRANSFORM", element.name, "不能用 transform，座標直接寫絕對值"

    nodes, node_problems = framed(by_class["node"])
    groups, group_problems = framed(by_class["group"])
    labels, label_problems = framed(by_class["label"])
    yield from node_problems + group_problems + label_problems

    for element, box in nodes + groups:
        if any(value % GRID for value in box.values):
            yield "E-GRID", element.name, "x、y、寬、高要是 4 的倍數：" + "、".join(f"{v:g}" for v in box.values)

    for element, box in nodes + groups + labels:
        if canvas is not None and not canvas.contains(box):
            yield "E-OUTSIDE", element.name, "框超出 viewBox"

    for node, box in nodes:
        yield from lint_text(node, box, NODE_TEXT_PADDING)
        for group, frame in groups:
            if frame.overlaps(box) and not frame.contains(box):
                yield "E-GROUP-STRADDLE", node.name, f"{group.name} 節點一半在群組內、一半在外"
    for label, box in labels:
        yield from lint_text(label, box, LABEL_TEXT_PADDING)

    for (a, box_a), (b, box_b) in combinations(nodes, 2):
        if box_a.overlaps(box_b):
            yield "E-NODE-OVERLAP", a.name, f"{b.name} 兩個節點框重疊"

    for edge in by_class["edge"]:
        yield from lint_edge(edge, nodes, canvas, check_ends=not node_problems)

    for index, (label, box) in enumerate(labels):
        for other, frame in labels[index + 1:] + nodes:
            if box.overlaps(frame):
                yield "E-LABEL-OVERLAP", label.name, f"{other.name} 標籤壓到這個元素"


def command_lint(paths):
    problems = 0
    for path in paths:
        try:
            with open(path, "rb") as handle:
                data = handle.read()
        except OSError as error:
            print(f"讀不到 {path}：{error.strerror}", file=sys.stderr)
            return 2
        try:
            found = list(lint(parse(data)))
        except expat.ExpatError as error:
            found = [("E-XML", f"第{error.lineno}行", f"不是合法的 XML：{error}")]
        except (ValueError, LookupError) as error:
            found = [("E-XML", "第1行", f"讀不懂宣告的編碼，改存 UTF-8：{error}")]
        suffix = f"（{path}）" if len(paths) > 1 else ""
        for code, name, message in found:
            print(f"{code} {name} {message}{suffix}")
        problems += len(found)
    if problems:
        return 1
    print("OK 0 個問題")
    return 0


def main(argv):
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", newline="\n")
    if len(argv) < 2 or argv[0] != "lint":
        print("用法：svg-diagram.sh lint <svg>…", file=sys.stderr)
        return 2
    return command_lint(argv[1:])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
