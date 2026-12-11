"""Compile local PDF evidence into one independently loadable module per subject."""
import bisect
import collections
import csv
import hashlib
import json
import re
import tempfile
import os
import unicodedata
from pathlib import Path

import pymupdf as pdf
from PIL import Image
from validate_bank import check

ROOT = Path(__file__).resolve().parents[1]
BANK = ROOT / 'assets/bank'
IMAGES = ROOT / 'assets/pages'
REPORT = ROOT / 'coverage'
CASES = json.loads((ROOT / 'tools/cases.json').read_text())
GAP = '[…]'


def clean(value):
    return ' '.join(unicodedata.normalize('NFC', value).replace('\x08', '').split())


def key(value):
    return re.sub(r'[^\w<>≥≤↑↓+%-]+', ' ', value.casefold()).strip()


def lines(page):
    for block in page.get_text('dict', flags=0)['blocks']:
        for line in block.get('lines', []):
            spans = line['spans']
            yield (clean(''.join(s['text'] for s in spans)), pdf.Rect(line['bbox']),
                   ' '.join(s['font'] for s in spans))


def chapters(book, start):
    entries = {}
    for page in book.pages(2, start):
        records = list(lines(page))
        for text, box, _ in records:
            if text.isdecimal() and box.x0 > page.rect.width * .7:
                title = ' '.join(t for t, b, _ in records if b.x0 < box.x0 - 20
                                 and abs(b.y1 - box.y1) < 3 and t)
                if title:
                    entries[start + int(text)] = title
    if start + 1 not in entries:
        raise ValueError(f'No first chapter in {book.name}')
    return entries


def normalized_rect(box, page):
    return [round(v / size, 6) for v, size in zip(box, [page.width, page.height] * 2)]


def split_fact(text):
    # Only mask a contiguous part of one complete printed line.
    line = re.sub(r'^\s*(?:[•-]|\d+[.)])\s*', '', text).strip()
    if (not line or any(ord(c) < 32 or 0xe000 <= ord(c) <= 0xf8ff for c in line)
            or line.count('(') != line.count(')') or not line.endswith(('.', ')', '%'))):
        return None
    match = re.fullmatch(r'(.{2,110}?(?:\s*:\s*|\s+(?:is|are|contains|forms|causes|supplies|drains into|arises from)\s+))(.{2,120})', line, re.I)
    if not match:
        match = re.fullmatch(r'((?:(?:Usually |Most commonly )?(?:Derived from|Located (?:in|at)|Associated with|Consists of|Characteri[sz]ed by|Presents with|Seen in|Supplied by|Drains into|Caused by|Attached to|Originates from|Diagnosed by|Composed of|Rich in|Deficiency of|Increased in|Decreased in|Measured by|Detected by|Indicated in|Innervated by|Transmitted by)|.{3,65}? (?:leads to|results in|connects to|originates from|is associated with|supplied by|attaches to|gives rise to))\s+)(.{3,100}\.)', line, re.I)
    if not match:
        match = re.fullmatch(r'(.{4,100}?\s+\()([^()]{3,85}\))\.?', line)
        if match:
            left, answer = match.groups()
            return left + GAP + ')' + ('.' if line.endswith('.') else ''), answer[:-1], line
        return None
    left, answer = match.groups()
    answer = answer.removesuffix('.').strip()
    if not re.search(r'[a-zA-Z0-9]', answer) or answer.endswith((',', ':', '/', '+', '-')):
        return None
    return left + GAP + ('.' if line.endswith('.') else ''), answer, line


def needs_review(name, chapter, raw):
    if name == 'forensic-medicine.pdf' and re.search(r'toxicology|asphyxial|ballistic|firearm', chapter, re.I):
        return True
    if name == 'microbiology.pdf' and re.search(r'culture|incubat|cultivat|bioterror|viral growth|propagat|aerosol|biological warfare|genetic transfer', raw, re.I):
        return True
    return bool(re.search(r'firearm|gunpowder|gunshot|lethal dose|fatal dose|bioweapon|bioterror|bullet trajectory', raw, re.I))


def dump(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, separators=(',', ':')) + '\n')


def compile_modules(bank, images_dir, report):
    for folder in (bank, images_dir, report):
        folder.mkdir(parents=True, exist_ok=True)
    seen, modules, pages, review = set(), [], [], []
    inputs = sorted((ROOT / 'source_materials').glob('*.pdf'))
    assert len(inputs) == 19
    for path in inputs:
        book = pdf.open(path)
        subject = 'Obstetrics & Gynaecology' if path.stem == 'obstetrics-gynaecology' else clean(book[0].get_text().splitlines()[0])
        slug = path.stem.replace(' (1)', '')
        start = next(i for i in range(2, 12) if 'active space' in book[i].get_text().lower())
        toc = chapters(book, start)
        starts = sorted(toc)
        cards, current, last_topic = [], '', ''
        for i, page in enumerate(book):
            number = i + 1
            chapter = toc[starts[bisect.bisect_right(starts, number)-1]] if i >= start else ''
            before, duplicates = len(cards), 0
            status = 'front matter'
            pdf.TOOLS.mupdf_warnings()
            raw = page.get_text()
            warnings = pdf.TOOLS.mupdf_warnings()
            unreliable = any(marker in warnings for marker in ('page may not be correct', 'no XObject subtype', 'Text may be lost or mispositioned'))
            if current != chapter:
                last_topic = chapter
            current = chapter
            if i >= start and unreliable:
                status = 'damaged page objects or misplaced PDF text'
                review.append([path.name, number, chapter, '', status])
            elif i >= start and needs_review(path.name, chapter, raw):
                status = 'editorial review'
                review.append([path.name, number, chapter, '', status])
            elif i >= start and 'active space' in raw.lower():
                status = 'processed'
                records = list(lines(page))
                printed = next((int(t) for t,b,_ in records if t.isdecimal() and b.y0 < 40), None)
                heads = sorted((b.y0,t) for t,b,f in records if 'IowanOldStyle' in f and t)
                images = [pdf.Rect(x['bbox']) for x in page.get_image_info() if x['width'] > 30 and x['height'] > 30]
                picture = f'{slug}-{number}.webp'
                def add(kind, prompt, answer, evidence, box, topic, visual=None):
                    nonlocal duplicates
                    # Repeated text facts count once across modules. Visual cards retain figure context.
                    sig = key(evidence) if kind == 'text' else key(prompt+' '+answer+' '+topic)
                    if kind == 'visual':
                        sig += f' {path.name} {number}'
                    if sig in seen:
                        duplicates += 1
                        return
                    assert answer and answer.casefold() in evidence.casefold()
                    if kind == 'text':
                        assert prompt.replace(GAP, answer) == evidence
                    seen.add(sig)
                    card = dict(id=hashlib.sha256((kind+'|'+sig).encode()).hexdigest()[:24],
                                kind=kind, page=number, printed=printed, chapter=chapter, topic=topic, aspect=round(page.rect.width/page.rect.height, 7),
                                prompt=prompt, answer=answer, evidence=evidence, image=picture,
                                box=normalized_rect(box, page.rect))
                    if visual:
                        card['figure'] = normalized_rect(visual & page.rect, page.rect)
                    cards.append(card)
                for doc,p,question,answer,parts in CASES:
                    if doc == path.name and p == number:
                        full = clean(raw).casefold()
                        assert all(part.casefold() in full for part in parts), (doc,p,parts)
                        box = next(b for t,b,_ in records if answer.casefold() in t.casefold())
                        add('case', question, answer, ' • '.join(parts), box, chapter)
                for t,b,font in records:
                    if not t or 'Swister' not in font or b.y0 < 35 or b.y1 > page.rect.height-20:
                        continue
                    topic = next((v for y,v in reversed(heads) if y <= b.y0+1), last_topic)
                    fact = split_fact(t)
                    if (fact and fact[0].replace(GAP, fact[1]) == fact[2] and key(fact[1]) not in {'m c','mc','rare','common','or','normal','most common','note'} and not fact[1].endswith('(OR)')):
                        prompt, answer, evidence = fact
                        sign = re.fullmatch(r"([A-Z][A-Za-z ’'-]{2,55} sign)\s*:\s*(.{8,115})\.", evidence, re.I)
                        if sign and len(sign[2].split()) >= 3 and not re.search(r'\b(?:negative|absent|except)\b', sign[1], re.I):
                            add('case', 'A clinical finding is described as “'+sign[2]+'”. Which sign is named on this page?',sign[1],evidence,b,topic)
                        else:
                            add('text', prompt, answer, evidence, b, topic)
                        continue
                    figure = next((im for im in images if im.width > 36 and im.height > 36
                                   and im.x0-1 <= (b.x0+b.x1)/2 <= im.x1+1 and
                                   (im.y0 < b.y0 < im.y1 or 0 <= b.y0-im.y1 < 10)), None)
                    if (figure and re.fullmatch(r"[A-Z][\w ’'()/&-]{2,58}\.?",t)
                            and not t.endswith(('/', '-', ' and', ' of', ' the'))
                            and key(t) not in {'individual','normal','low','high','increased','decreased','present','absent','common','rare','type','positive','negative','others','other','m c','seen in','mild','moderate','severe'}
                            and t.count('(')==t.count(')') and len(t.split())<=8):
                        add('visual', 'Identify the covered label in this figure.', t, t, b, topic, figure | b)
                    else:
                        review.append([path.name, number, chapter, f'{b.x0:.0f},{b.y0:.0f}', 'fragment or layout-dependent line'])
                if heads:
                    last_topic = heads[-1][1]
                if len(cards) > before:
                    target = images_dir / picture
                    pix = page.get_pixmap(matrix=pdf.Matrix(1.65,1.65), alpha=False)
                    Image.frombytes('RGB', (pix.width,pix.height), pix.samples).save(target, 'WEBP', quality=78, method=1)
            elif i >= start:
                status = 'no study layout detected'
                review.append([path.name, number, chapter, '', status])
            pages.append([path.name,number,chapter,status,len(cards)-before+duplicates,len(cards)-before,duplicates])
        dump(bank / (slug+'.json'), cards)
        modules.append(dict(name=subject, pdf=path.name, module=slug, count=len(cards),
                            pages=len(book), chapters=list(toc.values()), sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
        print(path.name,len(book),len(toc),len(cards),flush=True)
    dump(bank/'index.json', modules)
    for name, header, rows in [('pages',['pdf','page','chapter','status','generated','validated','duplicates'],pages),
                               ('manual_review',['pdf','page','chapter','position','reason'],review)]:
        with (report/(name+'.csv')).open('w',newline='') as out:
            writer=csv.writer(out); writer.writerow(header);writer.writerows(rows)
    print('Pages / published / duplicates / review items:', len(pages),len(seen),sum(r[-1] for r in pages),len(review))


def main():
    # Publish only a complete, independently validated generation.
    with tempfile.TemporaryDirectory(prefix='.bank-build-', dir=ROOT) as work:
        stage = Path(work)
        target_dirs = (BANK, IMAGES, REPORT)
        outputs = [stage / path.relative_to(ROOT) for path in target_dirs]
        compile_modules(*outputs)
        check(bank=outputs[0], images_dir=outputs[1], report_dir=outputs[2])
        swapped = []
        try:
            for source, dest in zip(outputs, target_dirs):
                previous = stage / ('previous-' + dest.name)
                if dest.exists():
                    os.replace(dest, previous)
                swapped.append((dest, previous))
                os.replace(source, dest)
        except BaseException:
            for dest, previous in reversed(swapped):
                if dest.exists():
                    os.replace(dest, stage / ('failed-' + dest.name))
                if previous.exists():
                    os.replace(previous, dest)
            raise


if __name__ == '__main__':
    main()
