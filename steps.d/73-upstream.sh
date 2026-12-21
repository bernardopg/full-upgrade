#!/usr/bin/env bash
# Somente instalações locais conhecidas. Nunca substituir /usr/bin.
_upstream_tool() {
  python3 - "$1" <<'PY'
import hashlib, json, os, platform, re, shutil, subprocess, sys, tarfile, tempfile
from pathlib import Path

name = sys.argv[1]
home = Path.home()
link = home / ".local/bin" / name
backup = home / ".local/state/full-upgrade/upstream"

def run(*args, **kw):
    return subprocess.check_output(args, text=True, **kw).strip()

def api(path):
    return json.loads(run("curl", "-fsSL", "--retry", "2", "--max-time", "30",
                          "https://api.github.com/repos/" + path))

def digest(path):
    with path.open("rb") as f:
        return "sha256:" + hashlib.file_digest(f, "sha256").hexdigest()

def version(path):
    out = run(path, "version" if name in ("ipsw", "hostinger", "lightpanda") else "--version")
    return re.search(r"\d+\.\d+\.\d+(?:-nightly[^\s]*)?", out)[0]

def semver(s):
    if not re.fullmatch(r"\d+\.\d+\.\d+", s):
        raise ValueError(s)
    return tuple(map(int, s.split(".")))

def release(target):
    old = version(target)
    nightly = name == "lightpanda" and "-nightly" in old
    repo, pattern = {
        "ipsw": ("blacktop/ipsw", "ipsw_{}_linux_x86_64.tar.gz"),
        "hostinger": ("hostinger/api-cli", "hostinger-{}-linux-amd64.tar.gz"),
        "rcodesign": ("indygreg/apple-platform-rs", "apple-codesign-{}-x86_64-unknown-linux-musl.tar.gz"),
        "lightpanda": ("lightpanda-io/browser", "lightpanda-x86_64-linux"),
    }[name]
    data = api(repo + "/releases/" + ("tags/nightly" if nightly else "latest"))
    tag = data["tag_name"].removeprefix("apple-codesign/").removeprefix("v")
    if not nightly and semver(old) >= semver(tag):
        print(name, old, "já atualizado")
        return
    asset = next(a for a in data["assets"] if a["name"] == pattern.format(tag))
    sha = asset.get("digest")
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", sha or ""):
        raise ValueError("release sem SHA-256")
    if nightly and digest(target) == sha:
        print(name, old, "já atualizado")
        return
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        binary = Path(tmp) / name
        download = binary if name == "lightpanda" else Path(tmp) / "archive"
        subprocess.run(["curl", "-fsSL", "--proto", "=https", "--retry", "2", "--max-time",
                        "240", asset["browser_download_url"], "-o", download], check=True)
        if digest(download) != sha:
            raise ValueError("SHA-256 divergente")
        if download != binary:
            with tarfile.open(download, "r:gz") as tar, binary.open("xb") as f:
                member = next(m for m in tar if m.isfile() and Path(m.name).name == name)
                shutil.copyfileobj(tar.extractfile(member), f)
        binary.chmod(0o755)
        new = version(binary)
        if (nightly and "-nightly" not in new) or (not nightly and new != tag):
            raise ValueError("versão inesperada: " + new)
        backup.mkdir(parents=True, exist_ok=True, mode=0o700)
        shutil.copy2(target, backup / (name + ".previous"))
        binary.replace(target)
        print(name, old, "→", new)

def xtool(target):
    root = home / ".local/lib/omarchy-apple-dev"
    old = run(target, "--version").removeprefix("xtool commit ")
    if not re.fullmatch("[0-9a-f]{40}", old) or target != root / ("xtool-" + old) / "xtool":
        raise ValueError("layout xtool desconhecido")
    rev = api("x86sim/xtool/commits/omarchy-platforms")["sha"]
    if rev == old:
        print("xtool omarchy-platforms", old, "já atualizado")
        return
    if not re.fullmatch("[0-9a-f]{40}", rev) or api("x86sim/xtool/compare/" + old + "..." + rev)["status"] != "ahead":
        raise ValueError("histórico xtool divergente")
    swift, = (home / ".local/share/x86sim-dev/toolchains").glob("swift-*/usr/bin/swift")
    dest = root / ("xtool-" + rev)
    with tempfile.TemporaryDirectory(dir=root) as tmp:
        src = Path(tmp) / "src"
        run("git", "clone", "--depth=1", "-b", "omarchy-platforms", "https://github.com/x86sim/xtool.git", src)
        if run("git", "rev-parse", "HEAD", cwd=src) != rev:
            raise ValueError("branch alterada")
        run(swift, "build", "-c", "release", "--product", "xtool", cwd=src,
            env=dict(os.environ, PATH=str(swift.parent) + ":" + os.environ["PATH"], XTOOL_VERSION="commit " + rev))
        stage = Path(tmp) / "stage"
        shutil.copytree(target.parent, stage)
        shutil.copy2(src / ".build/release/xtool", stage / "xtool")
        run("patchelf", "--set-rpath", "$ORIGIN", stage / "xtool")
        if run(stage / "xtool", "--version") != "xtool commit " + rev:
            raise ValueError("build xtool incorreto")
        stage.rename(dest)
        with tempfile.TemporaryDirectory(dir=link.parent) as d:
            temp = Path(d) / "xtool"
            temp.symlink_to(dest / "xtool")
            temp.replace(link)
        print("xtool", old, "→", rev)

def simulator():
    def idle():
        d = json.loads(run("x86sim", "device", "list", "--json"))
        limits = d["limits"]
        usage = limits["usage"]
        return (d["schema"] == 1 and d["phones"] and
                all(p["state"] == "off" and p["processes"] == 0 for p in d["phones"]) and
                usage["devices"] == 0 and usage["running"] == usage["starting"] == usage["watches"] == []
                and limits["held"] == limits["waiting"] == [])
    if not idle():
        print("x86sim adiado: desligamento não confirmado")
        return
    check = subprocess.run(["x86sim", "update", "--check", "--json"], stdout=subprocess.PIPE, text=True)
    data = json.loads(check.stdout)
    if data["error"] or check.returncode not in (0, 3) or data["update_available"] is not (check.returncode == 3):
        raise ValueError("consulta x86sim inconsistente")
    if check.returncode == 0:
        print("x86sim", data["current"], "já atualizado")
        return
    if not idle():
        print("x86sim adiado: estado mudou durante a consulta")
        return
    result = json.loads(run("x86sim", "update", "--json"))
    if result["error"] or not result["installed"]:
        raise ValueError("atualização x86sim não confirmada")
    print("x86sim", data["current"], "→", result["installed"])

def uxplay():
    def installed():
        return run("pacman", "-Q", "uxplay-git").split()[1]
    rev = api("FDH2/UxPlay/commits/HEAD")["sha"]
    def current():
        return rev.startswith(re.search(r"\.g?([a-f0-9]{7,40})-", installed())[1])
    if not current():
        subprocess.run(["paru", "-S", "--rebuild", "--noconfirm", "uxplay-git"], check=True)
        if not current():
            raise ValueError("pacote UxPlay não corresponde ao upstream")
    print("uxplay-git", installed(), rev[:10])

if name == "uxplay":
    uxplay()
elif name == "x86sim":
    simulator()
elif platform.machine() == "x86_64":
    target = link.resolve(strict=True)
    if target.stat().st_uid != os.getuid():
        raise ValueError("binário de outro usuário")
    if name == "xtool":
        xtool(target)
    elif target == link or (name == "lightpanda" and target == Path("/mnt/devcache/home/lightpanda/lightpanda")):
        release(target)
    else:
        raise ValueError("link não gerenciado")
PY
}

update_ipsw() { _upstream_tool ipsw; }

update_hostinger() { _upstream_tool hostinger; }

update_rcodesign() { _upstream_tool rcodesign; }

update_lightpanda() { _upstream_tool lightpanda; }

update_xtool() { _upstream_tool xtool; }

update_x86sim() { _upstream_tool x86sim; }

update_uxplay() { _upstream_tool uxplay; }
