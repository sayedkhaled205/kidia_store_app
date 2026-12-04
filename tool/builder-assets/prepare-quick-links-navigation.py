"""Prepare immutable editor assets from a pinned live baseline; does not deploy."""
from pathlib import Path
import hashlib
import json
import re
import sys


def digest(data):
    return hashlib.sha256(data).hexdigest()


def declaration(source, name):
    found = re.search(r'^([ \t]*)function ' + name + r'\(', source, re.M)
    assert found, name
    end = source.index('\n' + found[1] + '}', found.end()) + len(found[1]) + 2
    return source[found.start():end]


def prepare(baseline, fixture, editor_source, output, runtime=None):
    files = {}
    def emit(prefix, suffix, text):
        data = text.encode('utf-8')
        name = prefix + digest(data)[:12] + suffix
        files[name] = data
        return name
    def read(name):
        return (baseline / name).read_text(encoding='utf-8')

    old_home = 'screens-navigation-banners-77c0db96dbfa/home-field-580e31b80696.html'
    old_editor = 'assets/home-source-action-v2-7c5b1c70298c.js'
    old_frame = 'assets/screen-frame-source-action-v2-d21aa71a8bcf.js'
    old_frame_html = 'screen-frame-source-action-v2-d21aa71a8bcf.html'
    old_central = 'assets/original-central-circle-6a39ca71c7d7.js'

    markup = fixture.read_text(encoding='utf-8')
    start = markup.index('<div class="mobishop-quick-carousel-controls"')
    marker = '<div class="mobishop-repeatable-items mobishop-quick-link-items">'
    controls = markup[start:markup.index(marker, start)]
    home = read(old_home)
    matches = list(re.finditer(re.escape(marker), home))
    assert len(matches) >= 1, 'No Quick Links templates'
    for match in reversed(matches):
        preceding = home[:match.start()]
        names = list(re.finditer(r'name="blocks\[([^\]]+)\]\[settings\]\[show_labels\]"', preceding))
        assert names and match.start() - names[-1].end() < 2500, 'Quick Links insertion boundary changed'
        prefix = names[-1][1]
        home = home[:match.start()] + controls.replace('blocks[17]', 'blocks[' + prefix + ']') + home[match.start():]
    home_name = emit('screens-navigation-banners-77c0db96dbfa/home-navigation-', '.html', home)

    editor = read(old_editor)
    helper = declaration(editor_source.read_text(encoding='utf-8'), 'refreshQuickLinkNavigation')
    anchor = '\tfunction refreshQuickLinkControls(scope) {'
    assert editor.count(anchor) == 1
    editor = editor.replace(anchor, helper + '\n\n' + anchor + '\n\t\trefreshQuickLinkNavigation(scope);', 1)
    editor_name = emit('assets/home-navigation-', '.js', editor)

    frame = read(old_frame)
    assert frame.count(Path(old_home).stem) == 1 and old_editor in frame
    frame = frame.replace(Path(old_home).stem, Path(home_name).stem).replace(old_editor, editor_name)
    ranges = re.search(r'const ranges = (\{[^\n]+\});', frame)
    assert ranges, 'Preview data ranges missing'
    values = json.loads(ranges[1]); values['quick_links'].update({'arrow_size': [22,16,32], 'interval_ms': [4500,2000,15000]})
    frame = frame[:ranges.start(1)] + json.dumps(values,separators=(',',':'),ensure_ascii=False) + frame[ranges.end(1):]
    anchor = "    if (type === 'hero_slider') {"
    assert frame.count(anchor) == 1
    normalize = """    if (type === 'quick_links') {
      if (!['circle', 'rounded', 'plain'].includes(result.arrow_style)) result.arrow_style = 'circle';
      for (const [key, fallback] of [['arrow_color', '#1F2933'], ['arrow_background', '#FFFFFF']]) {
        if (!/^#(?:[0-9a-f]{3}|[0-9a-f]{6})$/i.test(String(result[key] || ''))) result[key] = fallback;
      }
    }
"""
    frame = frame.replace(anchor, normalize + anchor, 1)
    frame_name = emit('assets/screen-frame-navigation-', '.js', frame)

    frame_html = read(old_frame_html)
    assert frame_html.count(old_frame) == 1
    css = editor_source.with_suffix('.css').read_text(encoding='utf-8')
    css_start = css.index('/* Quick Links navigation panel:')
    css_end = css.index('/* End Quick Links navigation panel. */', css_start)
    assert frame_html.count('</head>') == 1
    frame_html = frame_html.replace('</head>', '<style>' + css[css_start:css_end] + '</style></head>')
    frame_html_name = emit('screen-frame-navigation-', '.html', frame_html.replace(old_frame,frame_name))
    central = read(old_central)
    assert central.count(old_frame_html) == 2
    central = central.replace(old_frame_html, frame_html_name)
    runtime_prefix = None
    if runtime:
        runtime_files = {}
        for p in runtime.rglob('*'):
            if not p.is_file():
                continue
            name = p.relative_to(runtime).as_posix()
            if name.endswith(('.symbols', '.map')) or any(x in name for x in ['experimental_webparagraph', '/skwasm', '/wimp']):
                continue
            runtime_files[name] = p.read_bytes()
        assert {'index.html', 'main.dart.js', 'flutter_bootstrap.js'} <= runtime_files.keys()
        assert b'<base href="./">' in runtime_files['index.html']
        assert b'__mobishopStartFlutterPreview' in runtime_files['flutter_bootstrap.js']
        runtime_files['.htaccess'] = (Path(__file__).resolve().parents[1] / 'cms-preview.htaccess').read_bytes()
        runtime_hash = digest(json.dumps({n:digest(b) for n,b in sorted(runtime_files.items())},sort_keys=True).encode())
        runtime_prefix = 'assets/flutter-preview-navigation-' + runtime_hash[:12]
        old_runtime = 'assets/flutter-preview-circle-605140bd334a'
        assert central.count(old_runtime) == 2
        central = central.replace(old_runtime, runtime_prefix)
        files.update({runtime_prefix + '/' + n: data for n,data in runtime_files.items()})
    central_name = emit('assets/original-central-navigation-', '.js', central)
    index = read('index.html')
    assert index.count(old_central) == 1
    index_name = emit('index-navigation-', '-review.html', index.replace(old_central,central_name))

    output.mkdir(parents=True,exist_ok=True)
    for name,data in files.items():
        target=output/'staged'/name; target.parent.mkdir(parents=True,exist_ok=True); target.write_bytes(data)
    manifest={'protocol':1,'tag':digest(files[index_name])[:12],
      'baseline':{name:digest((baseline/name).read_bytes()) for name in ['index.html',old_home,old_editor,old_frame,old_frame_html,old_central]},
      'outputs':{name:digest(data) for name,data in files.items()},
      'review':index_name,'after_index_sha256':digest(files[index_name]),
      'index_last':True,'merchant_state_changed':False,
      'quick_links_insertions':len(matches),'preview_runtime_pending':runtime is None,
      'preview_runtime_prefix':runtime_prefix}
    (output/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    print(json.dumps({'review':index_name,'insertions':len(matches),'files':len(files)}))


if __name__ == '__main__':
    prepare(*map(Path,sys.argv[1:]))
