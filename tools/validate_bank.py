"""Independently reopen all PDF pages and check the shipped card evidence and image masks."""
import collections
import csv
import hashlib
import json
import math
import unicodedata
from pathlib import Path

import pymupdf as pdf
from PIL import Image, ImageChops, ImageStat

ROOT = Path(__file__).resolve().parents[1]
BANK = ROOT / 'assets/bank'
REPORT = ROOT / 'coverage'


def text(value):
    return ' '.join(unicodedata.normalize('NFC', value).replace('\x08', '').split())


def check(bank=BANK, images_dir=ROOT/'assets/pages', report_dir=REPORT):
    index = json.loads((bank/'index.json').read_text())
    pages = list(csv.DictReader((report_dir/'pages.csv').open()))
    reviews = collections.Counter(r['pdf'] for r in csv.DictReader((report_dir/'manual_review.csv').open()))
    seen, images, totals, summaries = set(), set(), collections.Counter(), []
    for module in index:
        filename = module['pdf']
        source = ROOT/'source_materials'/filename
        assert hashlib.file_digest(source.open('rb'),'sha256').hexdigest() == module['sha256']
        book = pdf.open(source)
        items = json.loads((bank/(module['module']+'.json')).read_text())
        by_page = collections.defaultdict(list)
        for q in items:
            assert q['id'] not in seen and q['chapter'] in module['chapters'] and 1<=q['page']<=len(book)
            seen.add(q['id'])
            by_page[q['page']].append(q)
        coverage = {int(r['page']): r for r in pages if r['pdf']==filename}
        assert set(coverage) == set(range(1,len(book)+1))
        for n,r in coverage.items():
            cards = by_page[n]
            assert len(cards)==int(r['validated'])
            if not cards:
                continue
            page=book[n-1]
            # Decode character records separately from the compiler's span extraction.
            source_lines={}
            for block in page.get_text('rawdict',flags=0)['blocks']:
                for line in block.get('lines',[]):
                    content=text(''.join(c['c'] for s in line['spans'] for c in s['chars']))
                    rect=tuple(round(v/s,6) for v,s in zip(line['bbox'], [page.rect.width,page.rect.height]*2))
                    source_lines.setdefault(rect,[]).append(content)
            page_text=text(page.get_text()).casefold()
            for q in cards:
                assert r['chapter']==q['chapter']
                box=tuple(q['box'])
                lines=source_lines[box]
                assert box[0]<box[2] and box[1]<box[3] and all(0<=v<=1 for v in box)
                answer=q['answer']
                if q['kind']=='case':
                    assert any(answer.casefold() in line.casefold() for line in lines)
                    assert all(part.casefold() in page_text for part in q['evidence'].split(' • '))
                else:
                    assert any(q['evidence'] in line for line in lines)
                    if q['kind']=='text':
                        assert q['prompt'].count('[…]')==1 and q['prompt'].replace('[…]',answer)==q['evidence']
                    else:
                        assert q['kind']=='visual' and answer==q['evidence']
                        fig=q['figure']
                        assert fig[0]<=box[0] and fig[1]<=box[1] and fig[2]>=box[2] and fig[3]>=box[3]
                asset=q['image']
                assert asset==f"{module['module']}-{n}.webp"
                if asset not in images:
                    with Image.open(images_dir/asset) as picture:
                        assert math.isclose(picture.width/picture.height,page.rect.width/page.rect.height,abs_tol=.002)
                        # Compare a downsample of the actual bundled pixels to a fresh source render.
                        src = page.get_pixmap(matrix=pdf.Matrix(1.65,1.65), alpha=False)
                        original = Image.frombytes('RGB',(src.width,src.height),src.samples)
                        archived = picture.convert('RGB')
                        size = (64,80)
                        delta=ImageChops.difference(original.resize(size,Image.Resampling.BOX),
                                                   archived.resize(size,Image.Resampling.BOX))
                        assert max(ImageStat.Stat(delta).mean)<3, (filename,n,'page raster mismatch')
                    images.add(asset)
                totals[q['kind']]+=1
        assert module['count']==len(items)
        summaries.append([module['name'],len(book),len(module['chapters']),len(items),sum(int(r['duplicates']) for r in coverage.values()),reviews[filename]])
    assert {p.name for p in images_dir.iterdir() if p.is_file()} == images
    assert len(index)==19 and len(seen)==sum(totals.values())
    report=['# Source coverage','',
        'Validation checks the original filename, SHA-256, physical page, source text, mask coordinates and page images against fresh PDF renders. Text prompts reconstruct the printed excerpt verbatim. Clinical items retain the cited findings. These are automated source checks. Editorial review of the remaining fragments is open.','',
        '| Subject | Pages inspected | Chapters | Validated cards | Duplicates | Review entries |','|---|---:|---:|---:|---:|---:|']
    for row in summaries:
        report.append('| '+' | '.join(map(str,row))+' |')
    report+=['| **Total** | '+' | '.join(str(sum(r[i] for r in summaries)) for i in range(1,6))+' |','',
             f"Published formats include {totals['text']:,} text recalls, {totals['case']:,} clinical questions and {totals['visual']:,} figure-label questions.",
             '','Each line in pages.csv reports generated candidates, validated items and duplicates for one physical page. manual_review.csv gives source locations for layout-dependent fragments or withheld pages. Multiple entries can refer to one diagram. Review entries are not a count of potential questions.','']
    (report_dir/'SUMMARY.md').write_text('\n'.join(report))
    print('Verified',len(seen),'cards and',len(images),'page images across',len(pages),'PDF pages.')


if __name__=='__main__':
    check()
