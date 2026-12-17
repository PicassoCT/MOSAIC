"""Verify a downloaded release candidate on native Windows, without global data."""
import argparse
import ctypes as C
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(8 * 1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--downloads', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--version', required=True)
    parser.add_argument('--commit', required=True)
    args = parser.parse_args()
    assert os.name == 'nt', 'This check requires native Windows'
    downloads, output = args.downloads.resolve(), args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    manifest = json.loads((downloads / 'manifest.json').read_text())
    assert manifest['game_version'] == args.version
    assert manifest['source_commit'] == args.commit
    name = f'Mosaic_v{args.version}_windows-portable.zip'
    archive = downloads / name
    entry = next(item for item in manifest['artifacts'] if item['path'] == name)
    if not archive.exists():
        parts = json.loads((downloads / 'download-parts.json').read_text())['artifacts'][name]['parts']
        with archive.open('xb') as target:
            for part in parts:
                source = downloads / part['path']
                assert source.stat().st_size == part['bytes'] and digest(source) == part['sha256'], source
                with source.open('rb') as stream:
                    shutil.copyfileobj(stream, target)
    assert archive.stat().st_size == entry['bytes'] and digest(archive) == entry['sha256']
    root = output / 'MOSAIC portable path with spaces'
    with zipfile.ZipFile(archive) as bundle:
        for member in bundle.namelist():
            target = (root / member).resolve()
            assert target.is_relative_to(root), member
        bundle.extractall(root)
    embedded = json.loads((root / 'manifest.json').read_text())
    assert embedded['source_commit'] == args.commit
    for item in embedded['payload_files']:
        path = root / item['path']
        assert path.stat().st_size == item['bytes'] and digest(path) == item['sha256'], path
    data = root / 'data'
    engine = data / 'engine/mosaic-pinned'
    env = os.environ.copy()
    env.update(SPRING_DATADIR=str(data), SPRING_WRITEDIR=str(data), SPRING_ISOLATED=str(engine))
    home, temp = root / 'state/home', root / 'state/tmp'
    home.mkdir(parents=True)
    temp.mkdir(parents=True)
    java = root / 'runtime/bin/java.exe'
    def run(command):
        result = subprocess.run(list(map(str, command)), cwd=root, env=env, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
        assert result.returncode == 0, result.stdout
        return result.stdout.strip()
    java_version = run([java, '--version'])
    engine_version = run([engine / 'spring-headless.exe', '--version'])
    lobby_args = ['--skylobby-root', str(root / 'state/lobby'), '--spring-root', str(data),
                  '--server-url', 'lobby.springrts.com:8200', '--filter-battles', 'MOSAIC', '--no-update-check']
    # This pinned lobby has no --help option. Execute its actual argument parser
    # with the launcher's arguments, without opening a GUI or signing in.
    expression = "(require '[spring-lobby.main :as m] '[clojure.tools.cli :as cli]) "
    expression += "(let [parsed (cli/parse-opts " + json.dumps(lobby_args) + " m/cli-options :in-order true)] "
    expression += '(if (seq (:errors parsed)) (do (println (:errors parsed)) (System/exit 1)) '
    expression += '(do (println "MOSAIC_LOBBY_CLI_OK") (System/exit 0))))'
    lobby_check = run([java, f'-Duser.home={home}', f'-Djava.io.tmpdir={temp}', '-cp',
                       root / 'lobby/skylobby.jar', 'clojure.main', '-e', expression])
    assert 'MOSAIC_LOBBY_CLI_OK' in lobby_check
    for flag in ('--skylobby-root', '--spring-root', '--server-url', '--filter-battles', '--no-update-check'):
        assert flag in (root / 'Start-Mosaic.cmd').read_text(), flag
    # The MinGW unitsync DLL and CPython use different Windows CRTs. Start a
    # fresh process with the launcher environment already set, so both CRTs
    # inherit the same data paths instead of relying on Python's live updates.
    native_report = output / 'windows-native.json'
    run([sys.executable, Path(__file__).resolve(), '--unitsync', root, args.version, native_report])
    native = json.loads(native_report.read_text())
    evidence = dict(passed=True, game_version=args.version, source_commit=args.commit,
                    java=java_version, engine=engine_version, verified_payload_files=len(embedded['payload_files']),
                    scope='Native Windows Java, lobby argument parsing, headless engine, unitsync game/map discovery, isolation and payload hashes; no rendered match or lobby sign-in',
                    performance_gate='unverified', **native)
    (output / 'windows-smoke.json').write_text(json.dumps(evidence, indent=2) + '\n')
    print(json.dumps(evidence, indent=2))


def verify_unitsync(root, version):
    root = Path(root).resolve()
    data = root / 'data'
    engine = data / 'engine/mosaic-pinned'
    embedded = json.loads((root / 'manifest.json').read_text())
    os.chdir(root)
    dll_path = os.add_dll_directory(str(engine))
    api = C.CDLL(str(engine / 'unitsync.dll'))
    def fn(name, result, *arguments):
        method = getattr(api, name)
        method.restype, method.argtypes = result, arguments
        return method
    fn('SetSpringConfigFile', None, C.c_char_p)(str(data / 'springsettings.cfg').encode())
    assert fn('Init', C.c_int, C.c_bool, C.c_int)(False, 0) == 1
    try:
        count = fn('GetPrimaryModCount', C.c_int)()
        index = fn('GetPrimaryModIndex', C.c_int, C.c_char_p)(f'MOSAIC {version}'.encode())
        print('Native game discovery:', count, index, flush=True)
        directories = [fn('GetDataDirectory', C.c_char_p, C.c_int)(i).decode()
                       for i in range(fn('GetDataDirectoryCount', C.c_int)())]
        print('Native data directories:', directories, flush=True)
        assert count == 1 and index >= 0, (count, index, directories)
        game = fn('GetPrimaryModArchive', C.c_char_p, C.c_int)(index).decode()
        checksum = fn('GetPrimaryModChecksum', C.c_uint, C.c_int)(index)
        assert game.lower() == f'Mosaic_v{version}.sd7'.lower() and checksum != 0
        maps = [fn('GetMapName', C.c_char_p, C.c_int)(i).decode()
                for i in range(fn('GetMapCount', C.c_int)())]
        assert embedded['inputs']['map']['version'] in maps, maps
        directories = [fn('GetDataDirectory', C.c_char_p, C.c_int)(i).decode()
                       for i in range(fn('GetDataDirectoryCount', C.c_int)())]
        assert all(Path(path).resolve().is_relative_to(root) for path in directories), directories
        errors = []
        next_error = fn('GetNextError', C.c_char_p)
        while True:
            error = next_error()
            if not error:
                break
            errors.append(error.decode())
        assert not errors, errors
        return dict(game=game, checksum=checksum, maps=maps, data_directories=directories)
    finally:
        api.UnInit()
        dll_path.close()


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == '--unitsync':
        report = Path(sys.argv[4]).resolve()
        report.write_text(json.dumps(verify_unitsync(sys.argv[2], sys.argv[3]), indent=2) + '\n')
    else:
        main()
