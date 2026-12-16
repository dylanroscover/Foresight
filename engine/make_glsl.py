"""writes the constants in the shader include (embody/project1/foresight/foresight_glsl.glsl, between its two marker lines) from the c++ sources, so the
shader include names the same channels, history rows and texture rows the operator writes.
run after changing fs_channels.inc, the history rows in foresight_extras.h or the layout in foresight_publish.h:
  python make_glsl.py"""
import os, re

here = os.path.dirname(os.path.abspath(__file__))
read = lambda name: open(os.path.join(here, name), encoding='utf-8').read()


def enum(text, first):
    """the names of the enum that starts with 'first', with their values."""
    body = re.search(r'enum\s*\{\s*(' + first + r'\b.*?)\}', text, re.S).group(1)
    out, nxt = {}, 0
    for item in (i.strip() for i in body.split(',')):
        if not item:
            continue
        name, _, expr = (s.strip() for s in item.partition('='))
        if expr:
            nxt = sum(out[t] if t in out else int(t) for t in (s.strip() for s in expr.split('+')))
        out[name] = nxt
        nxt += 1
    return out


def line(pairs):
    return 'const int ' + ', '.join('%s = %d' % p for p in pairs) + ';'


extras, publish = read('foresight_extras.h'), read('foresight_publish.h')
consts = {m.group(1): int(m.group(2)) for m in re.finditer(r'static const int (\w+) = (\d+)', extras + publish)}
for m in re.finditer(r'static const int ((?:\w+ = \d+(?:, )?)+);', publish):      # several on one line
    consts.update({k: int(v) for k, v in re.findall(r'(\w+) = (\d+)', m.group(1))})
chans = re.findall(r'X\((\w+)\)', read('fs_channels.inc'))
hist = enum(extras, 'H_LEVEL')
meta = enum(publish, 'META')
rows = ['// the channels, in the operator\'s order: fs(FS_TENSION)']
rows += [line([('FS_' + n.upper(), i + k) for k, n in enumerate(chans[i:i + 6])]) for i in range(0, len(chans), 6)]
rows += ['// the rows of the history: fs_history(FS_H_LEVEL, secondsAgo). the twelve note classes run on from FS_H_CHROMA']
names = [(n, v) for n, v in hist.items() if n != 'N_HIST']
rows += [line([('FS_' + n, v) for n, v in names[i:i + 6]]) for i in range(0, len(names), 6)]
rows += ['// the texture: its size, where each block of rows starts, and row 0 past the channels']
rows += [line([('FS_TEX_W', consts['TEX_W']), ('FS_TEX_H', consts['TEX_H']), ('FS_BANDS', consts['NB']), ('FS_EXPECT_STEPS', consts['EXPECT_STEPS'])]),
         line([('FS_' + k, consts[k]) for k in ('ROW_NOW', 'ROW_SPECTRUM', 'ROW_BEATS', 'ROW_MARKS', 'ROW_EVENTS', 'ROW_EXPECT', 'ROW_HIST', 'ROW_SPECTROGRAM')]),
         line([('FS_' + n, v) for n, v in meta.items() if n != 'META'])]

path = os.path.join(here, '..', 'embody', 'project1', 'foresight', 'foresight_glsl.glsl')
text = open(path, encoding='utf-8').read()
a, b = text.index('// >>> generated'), text.index('// <<< generated')
head = text[a:text.index('\n', a) + 1]
open(path, 'w', encoding='utf-8', newline='\n').write(text[:a] + head + '\n'.join(rows) + '\n' + text[b:])
print('%d channels, %d history rows, texture %d x %d' % (len(chans), hist['N_HIST'], consts['TEX_W'], consts['TEX_H']))
