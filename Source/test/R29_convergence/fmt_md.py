# -*- coding: utf-8 -*-
"""Форматирование markdown-отчётов по fds_doc_formatting:
неразрывный пробел (U+00A0) между группами разрядов и между числом и единицей, UTF-8 с BOM,
контроль запрещённых символов (';', длинное тире, эмодзи).
Использование: python fmt_md.py <file.md> [...]
"""
import re, sys, io
NB = "\u00a0"
UNITS = r"(кВт/м²|кВт|кг/с|м²|м³|ГБ|МВт|°C|мин|м|с|ч)(?=[\s,.)]|$)"

def fmt(text):
    # разряды: 1 234 567 -> 1<NB>234<NB>567 (только внутри чисел с пробелами-разделителями)
    text = re.sub(r"(?<=\d) (?=\d{3}(?!\d))", NB, text)
    # число + единица
    text = re.sub(r"(?<=\d) " + UNITS, lambda m: NB + m.group(1), text)
    return text

def check(text, path):
    body = re.sub(r"`[^`]*`", "", text)          # исключаем кодовые фрагменты
    probs = []
    for i, line in enumerate(body.splitlines(), 1):
        if ";" in line: probs.append((i, "точка с запятой"))
        if "\u2014" in line: probs.append((i, "длинное тире"))
        if re.search(r"[\U0001F300-\U0001FAFF\u2600-\u27BF]", line): probs.append((i, "эмодзи"))
    for i, p in probs:
        print(f"  {path}:{i}: {p}")
    return len(probs)

if __name__ == "__main__":
    total = 0
    for p in sys.argv[1:]:
        raw = open(p, "rb").read()
        bom = raw.startswith(b"\xef\xbb\xbf")
        text = raw.decode("utf-8-sig")
        new = fmt(text)
        if new != text or not bom:
            open(p, "wb").write(b"\xef\xbb\xbf" + new.encode("utf-8"))
        n = check(new, p)
        total += n
        print(f"{p}: BOM+NBSP записаны, замечаний {n}")
    sys.exit(1 if total else 0)
