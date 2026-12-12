#!/usr/bin/env python3
"""Check the shipped Mason Lua script in real Neovim, with a local registry stub.

Extracts the heredoc between <<'LUA' and LUA from lib/steps/editor.sh and runs
it against a fake mason-registry: only outdated packages are installed, a
download-only failure exits 3 (warn), any other install failure or a registry
refresh failure exits 1 (fail).
"""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

if not shutil.which('nvim'):
    raise SystemExit('SKIP: Neovim is not installed')
source = (Path(__file__).resolve().parents[1] / 'lib/steps/editor.sh').read_text()
script = re.search(r"<<'LUA'\n(.*?)\nLUA\n", source, re.S).group(1)


def registry(fail_msg=None, refresh='true'):
    """Lua preload for a registry with one current and one outdated package."""
    if fail_msg is None:
        install = "cb(true)"
    else:
        install = "cb(false, %r)" % fail_msg
    return ("lua package.preload['mason-registry']=function() return {"
            f"refresh=function() return {refresh} end,"
            "get_installed_packages=function() return {"
            "{name='current',get_installed_version=function() return '1' end,"
            "get_latest_version=function() return '1' end,is_installing=function() return false end,"
            "install=function() error('current must not be installed') end},"
            "{name='old',get_installed_version=function() return '1' end,"
            "get_latest_version=function() return '2' end,is_installing=function() return false end,"
            "install=function(self, opts, cb) vim.schedule(function() " + install + " end) end}"
            "} end} end")


def run(preload):
    with tempfile.NamedTemporaryFile('w', suffix='.lua', delete=False) as f:
        f.write(script)
        path = f.name
    try:
        return subprocess.run(['nvim', '--headless', '-u', 'NONE', '-c', preload,
                               '-c', f'luafile {path}', '-c', 'qa'],
                              capture_output=True, text=True, timeout=60)
    finally:
        Path(path).unlink()


r = run(registry())
assert r.returncode == 0 and 'MASON_OK\told' in r.stdout, (r.returncode, r.stdout, r.stderr)
assert 'current' not in r.stdout, r.stdout

r = run(registry('spawn: wget failed. Failed to download file "https://x/y.tar.gz".'))
assert r.returncode == 3 and 'MASON_FAIL\told' in r.stdout, (r.returncode, r.stdout, r.stderr)

r = run(registry('installer crashed'))
assert r.returncode == 1 and 'MASON_FAIL\told' in r.stdout, (r.returncode, r.stdout, r.stderr)

r = run(registry(refresh='false'))
assert r.returncode == 1 and 'registry refresh failed' in r.stderr, (r.returncode, r.stdout, r.stderr)
print('Mason: outdated tools installed, download failure warns, other failures propagate OK')
