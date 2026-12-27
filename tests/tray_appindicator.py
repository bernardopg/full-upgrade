#!/usr/bin/env python3
"""Runnable checks for the embedded tray menu, without a desktop session."""
import ast
import datetime
import json
import re
from pathlib import Path
import subprocess
import textwrap
from types import SimpleNamespace
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / 'lib/tray.sh').read_text()
# O heredoc começa com o marcador de exclusão do kcov (comentário Python).
source = source.split("<<'PY'\n# kcov-excl-start", 1)[1].split('\nimport atexit', 1)[1].split('\nPY\n', 1)[0]
module = ast.parse('import atexit' + source)
functions = ast.Module(body=[n for n in module.body if isinstance(n, ast.FunctionDef)], type_ignores=[])

class Item:
    def __init__(self, label=''):
        self.label, self.children, self.enabled, self.image = label, [], True, None
    @classmethod
    def new_with_label(cls, label):
        return cls(label)
    def append(self, item): self.children.append(item)
    def prepend(self, item): self.children.insert(0, item)
    def insert(self, item, pos): self.children.insert(pos, item)
    def get_label(self): return self.label
    def set_label(self, value): self.label = value
    def get_submenu(self): return self.submenu
    def set_sensitive(self, value): self.enabled = value
    def set_image(self, value): self.image = value
    def set_always_show_image(self, value): pass
    def connect(self, *args): pass
    def show_all(self): pass
    def show(self): pass
    def set_submenu(self, menu): self.submenu, self.children = menu, menu.children

menus, notices = [], []
ctx = dict(re=re, running_now=False, RUN_LOCK='', json=json, datetime=datetime, textwrap=textwrap,
           os=__import__('os'), checking=False, check_error='', _menu_key=None,
           _relative_items={}, _previous_menus=[],
           LOG_DIR='', SELF='full-upgrade', FU_ROOT=str(ROOT), SYSTEM_ICON_DIR='/nonexistent',
           ICON_PLACEHOLDER='#bebebe', ICON_COLOR='#bebebe', MENU_ICON_PX=32, MENU_TEXT_W=28, TITLE='full-upgrade',
           ICON_CACHE_DIR=tempfile.mkdtemp(), _icon_color_probe=None,
           # Pixbuf e Image devolvem o caminho do SVG para o teste conferir o arquivo.
           GdkPixbuf=SimpleNamespace(Pixbuf=SimpleNamespace(new_from_file_at_size=lambda path, w, h: path)),
           GLib=SimpleNamespace(timeout_add_seconds=lambda *args: None, Error=Exception),
           Gtk=SimpleNamespace(Menu=Item, ImageMenuItem=Item, SeparatorMenuItem=Item,
                               Image=SimpleNamespace(new_from_pixbuf=lambda pixbuf: pixbuf),
                               main_quit=lambda: None),
           indicator=SimpleNamespace(set_menu=menus.append))
exec(compile(functions, '<tray>', 'exec'), ctx)
artcraft = {'state': 'updates', 'artcraft': 2,
            'artcraft_updates': ['photocraft v0.1.0 -> v0.2.0', 'pdfcraft v0.1.0 -> v0.2.0']}
assert ctx['_updates_total'](artcraft) == 2
ctx['rebuild_menu'](artcraft)
craft_menu = next(item for item in menus[-1].children if item.label == 'Suíte Artcraft (2)')
assert all(any(entry in child.label for child in craft_menu.children) for entry in artcraft['artcraft_updates'])
menus.clear()
ctx['_menu_key'] = None
entries = [('Aviso %d: ' % i) + 'autenticação expirada; abra pi e execute /login ' * 4 for i in range(35)]
data = {'state': 'attention', 'todo': 35, 'doctor_pending': entries}
ctx['rebuild_menu'](data)
menu = menus[-1]
pending = next(i for i in menu.children if i.label.startswith('Avisos'))
lines = [i.label for i in pending.children if i.label]
assert len(lines) > 35 and max(map(len, lines)) <= ctx['MENU_TEXT_W']
# No entry count cap or truncated tail: compare the complete wrapped output.
assert lines == [line for entry in entries for line in textwrap.wrap(entry, ctx['MENU_TEXT_W'], break_on_hyphens=False)]
assert next(i for i in menu.children if i.label == 'Atualizar').image.endswith('/full-upgrade-menu-update.svg')
ctx['rebuild_menu'](dict(data, prev_state='idle'))
assert len(menus) == 1, 'unchanged menu should preserve navigation'
ctx['rebuild_menu'](dict(data, state='running'))
assert not next(i for i in menus[-1].children if i.label == 'Atualizar').enabled
assert not next(i for i in menus[-1].children if i.label == 'Executar reparos').enabled

# Run the actual timeout worker synchronously: it must reset the checking flag,
# retain the cached data, and announce incomplete rather than successful checks.
def timeout(*args, **kwargs):
    raise subprocess.TimeoutExpired('full-upgrade', 300)
ctx.update(subprocess=SimpleNamespace(run=timeout, DEVNULL=subprocess.DEVNULL, TimeoutExpired=subprocess.TimeoutExpired),
           threading=SimpleNamespace(Thread=lambda target, daemon: SimpleNamespace(start=target)),
           GLib=SimpleNamespace(timeout_add_seconds=lambda *args: None, idle_add=lambda fn, *args: fn(*args)),
           load_state=lambda: data, apply_state=lambda value: None,
           desktop_notify=lambda *args: notices.append(args))
ctx['refresh'](True, True)
assert not ctx['checking']
assert ctx['check_error'] and notices[-1][0] == 'Verificação incompleta'
assert not any(n[0] == 'Verificação concluída' for n in notices)
print('Tray: complete details, icons, stable menus, action guards and timeout recovery OK')

# Plural correto, estado no ícone (não em glifo de texto) e fontes zeradas fora do resumo.
assert ctx['state_headline']({'state': 'attention', 'todo': 1}) == '1 item para revisar'
assert ctx['state_headline']({'state': 'updates', 'aur': 1}) == '1 atualização'
assert ctx['state_headline']({'state': 'updates', 'repo': 3}) == '3 atualizações'
assert ctx['updates_breakdown']({'repo': 0, 'aur': 1, 'flatpak': 0}) == '1 AUR'
# Pacote: nome e versões em linhas próprias; pendência: motivo recuado sob o item.
assert ctx['package_lines']('ioruba-desktop-bin 1.10.1-1 -> 1.10.2-1') == ['ioruba-desktop-bin', '   1.10.1-1 → 1.10.2-1']
pend = ctx['entry_lines']('→ Atualizar plugins DMS — trabalho local em andamento')
assert pend[0] == '→ Atualizar plugins DMS' and all(l.startswith('   ') for l in pend[1:])

# Textos relativos mudam no lugar, sem recriar o menu (o recriar quebrava a
# navegação e soltava widgets ainda usados pelo serializer dbusmenu).
now = datetime.datetime.now().astimezone()
timed = {'state': 'idle', 'checked_at': now.isoformat(),
         'last_run_at': (now - datetime.timedelta(minutes=5)).isoformat()}
ctx['_menu_key'] = None
menus.clear()
ctx['rebuild_menu'](timed)
# Verificação e último run em linhas curtas logo abaixo do estado (antes: um
# submenu "Resumo da execução" com uma linha; juntos não cabiam na largura).
labels = [i.label for i in menus[-1].children]
assert labels[1:3] == ['Verificado agora', 'Última execução há 5 min'], labels
assert 'Resumo da execução' not in labels
assert not menus[-1].children[1].enabled, 'metadado é secundário'
assert all(i.image for i in menus[-1].children[:3]), 'linhas do topo alinhadas: todas com ícone'
assert menus[-1].children[0].enabled, 'linha de estado não pode sair esmaecida'
real_relative = ctx['relative_time']
ctx['relative_time'] = lambda iso: 'há 7 min' if iso == timed['last_run_at'] else real_relative(iso)
ctx['refresh_relative_labels'](timed)
assert len(menus) == 1 and menus[-1].children[2].label == 'Última execução há 7 min'
ctx['relative_time'] = real_relative
assert ctx['meta_labels']({}) == {}
assert all(len(t) <= ctx['MENU_TEXT_W'] for t in ctx['meta_labels'](timed).values())

# Reinicialização pendente vira linha própria, com ícone, fora de submenu.
ctx['_menu_key'] = None
menus.clear()
ctx['rebuild_menu'](dict(timed, state='attention', reboot='kernel 7.3.4 → 7.3.5'))
reboot_item = next(i for i in menus[-1].children if i.label == 'Reinicialização pendente')
assert reboot_item.image.endswith('/full-upgrade-menu-reboot.svg')
assert [c.label for c in reboot_item.children] == ['kernel 7.3.4 → 7.3.5']
# Linhas de pacote legíveis (habilitadas) dentro do submenu.
ctx['_menu_key'] = None
menus.clear()
ctx['rebuild_menu']({'state': 'updates', 'repo': 1, 'repo_updates': ['flex 2.6.10-1 -> 2.6.15-1']})
repo_menu = next(i for i in menus[-1].children if i.label == 'Pacotes oficiais (1)')
assert [c.label for c in repo_menu.children] == ['flex', '   2.6.10-1 → 2.6.15-1']
assert all(c.enabled for c in repo_menu.children)
# Versão longa (pacote -git): a nova não pode sumir na reticência do host.
long_lines = ctx['package_lines']('rex 0.0.1794939798_g202b1b-1 -> 0.0.1794945000_gabcdef-1')
assert long_lines == ['rex', '   0.0.1794939798_g202b1b-1', '   → 0.0.1794945000_gabcdef-1']
assert all(len(l) <= ctx['MENU_TEXT_W'] + 2 for l in long_lines)
# Sem nenhuma fonte com itens, não sobra separador duplicado.
seps = [i for i in menus[-1].children if i.label == '']
ctx['_menu_key'] = None
menus.clear()
ctx['rebuild_menu']({'state': 'idle'})
kids = menus[-1].children
assert all(not (a.label == '' and b.label == '') for a, b in zip(kids, kids[1:])), [k.label for k in kids]
print('Tray: plural, package lines, breakdown and in-place relative labels OK')

# Atomic writes by an external runner update the menu without a network probe.
applied = []
ctx.update(STATE_FILE='/tmp/state.json', checking=False,
           load_state=lambda: dict(data, state='running'), apply_state=lambda value: (applied.append(value), ctx["rebuild_menu"](value)),
           GLib=SimpleNamespace(timeout_add_seconds=lambda *args: None, idle_add=lambda fn, *args: fn(*args)))
file = SimpleNamespace(get_path=lambda: '/tmp/state.json')
ctx['state_file_changed'](None, file, None, None)
assert applied[-1]['state'] == 'running'
assert not next(i for i in menus[-1].children if i.label == 'Atualizar').enabled
ctx['load_state'] = lambda: dict(data, state='attention')
ctx['state_file_changed'](None, file, None, None)
assert next(i for i in menus[-1].children if i.label == 'Atualizar').enabled
print('Tray: external state publications reload without network OK')

# Ícones: todo papel usado no menu tem SVG versionado, e o cabeçalho usa o
# ícone do estado do painel. Um nome sem arquivo sumiria do menu sem erro.
ctx['_menu_key'] = None
menus.clear()
full = dict(data, state='updates', reboot='kernel', repo=1, aur=1, flatpak=1, artcraft=1,
            repo_updates=['a 1-1 -> 1-2'], aur_updates=['b 1-1 -> 1-2'],
            flatpak_updates=['c'], artcraft_updates=['d'], checked_at=now.isoformat())
ctx['check_error'] = 'timeout'
ctx['rebuild_menu'](full)
ctx['check_error'] = ''
def walk(items):
    for item in items:
        yield item
        yield from walk(item.children)
images = [i.image for i in walk(menus[-1].children) if i.image]
assert images[0].endswith('/full-upgrade-tray-updates.svg')
assert len(images) >= 15 and all(Path(img).is_file() for img in images)
used = {Path(img).name for img in images}
shipped = {p.name for p in (ROOT / 'assets/icons').glob('full-upgrade-menu-*.svg')}
assert shipped <= used | {'full-upgrade-menu-report.svg', 'full-upgrade-menu-log-folder.svg'}, shipped - used
assert ctx['menu_image']('full-upgrade-menu-nao-existe') is None

# Tingimento: a cor neutra vira a do tema numa cópia em cache, o original fica.
ctx['ICON_COLOR'] = '#e6e0e9'
tinted = ctx['tinted_icon']('full-upgrade-tray-idle')
assert tinted.startswith(ctx['ICON_CACHE_DIR']) and '/e6e0e9/' in tinted
assert '#e6e0e9' in Path(tinted).read_text() and '#bebebe' not in Path(tinted).read_text()
assert '#bebebe' in (ROOT / 'assets/icons/full-upgrade-tray-idle.svg').read_text()
assert ctx['tinted_icon']('full-upgrade-tray-idle') == tinted
ctx['ICON_COLOR'] = 'vermelho'
ctx['Gtk'].Menu = lambda: (_ for _ in ()).throw(RuntimeError('sem display'))
assert ctx['icon_color']() == '#bebebe'
print('Tray: Material icons shipped, state icon in header and theme tint OK')

# Cópia órfã em ~/.local (install.sh antigo) não pode vencer o pacote.
tmp = Path(tempfile.mkdtemp())
(tmp / 'sys').mkdir(); (tmp / 'xdg/icons/hicolor/scalable/apps').mkdir(parents=True)
(tmp / 'sys/full-upgrade-tray-idle.svg').write_text('novo')
(tmp / 'xdg/icons/hicolor/scalable/apps/full-upgrade-tray-idle.svg').write_text('velho')
os_mod = ctx['os']
old_env = os_mod.environ.get('XDG_DATA_HOME')
os_mod.environ['XDG_DATA_HOME'] = str(tmp / 'xdg')
ctx.update(FU_ROOT=str(tmp / 'sem-root'), SYSTEM_ICON_DIR=str(tmp / 'sys'))
assert ctx['icon_source']('full-upgrade-tray-idle') == str(tmp / 'sys/full-upgrade-tray-idle.svg')
(tmp / 'sys/full-upgrade-tray-idle.svg').unlink()
assert ctx['icon_source']('full-upgrade-tray-idle').endswith('xdg/icons/hicolor/scalable/apps/full-upgrade-tray-idle.svg')
if old_env is None:
    os_mod.environ.pop('XDG_DATA_HOME')
else:
    os_mod.environ['XDG_DATA_HOME'] = old_env
print('Tray: packaged icons win over orphaned user-local copies OK')

# Notificações com plural correto ("1 avisos e pendências" antes).
notices.clear()
ctx.update(NOTIFICATIONS_ENABLED=True, desktop_notify=lambda *args: notices.append(args))
ctx['transition_notify']({'state': 'attention', 'prev_state': 'idle', 'todo': 1})
assert notices[-1][1] == '1 item precisa de revisão.', notices[-1]
ctx['transition_notify']({'state': 'attention', 'prev_state': 'idle', 'todo': 3})
assert notices[-1][1] == '3 itens precisam de revisão.', notices[-1]
print('Tray: notification plurals OK')


ctx["Gtk"].Menu = Item
# Três trocas rápidas precisam manter os widgets vivos até o timeout.
ctx["_previous_menus"].clear()
ctx["_menu_key"] = None
timers = []
ctx["GLib"].timeout_add_seconds = lambda delay, fn: timers.append((delay, fn))
for count in range(3):
    ctx["rebuild_menu"]({"state": "updates", "repo": count})
assert len(ctx["_previous_menus"]) == 3 and len(timers) == 1
assert timers[0][1]() is False
assert ctx["_previous_menus"] == [menus[-1]]

# Progresso real, inclusive quando latest.log foi trocado por outra tentativa.
with tempfile.TemporaryDirectory() as tmp:
    lock = Path(tmp, 'lock')
    log = Path(tmp, 'full-upgrade-20261227-020501-123.log')
    lock.write_text('123\n')
    log.write_text('▶ [  7/120] ▓░░░   5% Atualizar Go  +00:31\n')
    Path(tmp, 'latest.log').write_text('▶ [ 99/100] ▓▓▓░  99% Outro run  +00:40\n')
    ctx.update(LOG_DIR=tmp, RUN_LOCK=str(lock), running_now=True)
    timers.clear()
    ctx['GLib'].timeout_add_seconds = lambda *args: timers.append(args)
    ctx['rebuild_menu'](dict(full, state='running'))
    current = menus[-1]
    labels = [i.label for i in current.children]
    assert labels[:2] == ['5% · Etapa 7 de 120', 'Atualizar Go']
    assert 'Abrir log atual' in labels and 'Verificar agora' not in labels
    assert not any(s.startswith(('Pacotes', 'Avisos', 'Última', 'Reinicialização')) for s in labels)
    before = len(notices)
    ctx['refresh'](True, True)
    assert len(notices) == before and not ctx['checking']
    _, tick, *args = next(t for t in timers if t[0] == 3)
    log.write_text('x' * 70000 + '\n▶ [ 12/119] ▓░░░  10% Atualizar ' + 'a' * 40 + '  +01:05\n')
    assert tick(*args) and menus[-1] is current
    assert current.children[0].label == '10% · Etapa 12 de 119'
    assert len(current.children[1].label) == ctx['MENU_TEXT_W']
    lock.write_text('999')
    ctx['rebuild_menu']({'state': 'running'})
    assert not tick(*args)
    assert 'Abrir log atual' not in [i.label for i in menus[-1].children]
    ctx['rebuild_menu'](full)
    assert 'Verificar agora' in [i.label for i in menus[-1].children]
print('Tray: progresso, log do PID ativo e retorno ao resumo OK')
