"""Static checks for nMenu's Lua (no game needed).

    python -I tools/check.py [ROAM_DIR]

ROAM_DIR is the Roam workspace (the folder holding roam-client-scripting and roam-scripting); default: nMenu's parent.

1. Syntax: every .lua file compiles as Lua 5.4 (tools/luaparse, a tiny mlua program: `cargo build --release` in
   tools/luaparse first).
2. Names: every capitalised global function a client or server file calls exists on that side: a GTA VI native in
   roam-client-scripting/src/natives_gen.rs, a Roam client helper (citizen_client.lua, nativeui.lua), a server
   function (roam-scripting/Roam.Scripting/Lua/citizen.lua), or one nMenu defines itself.
3. Arity: calls to typed natives pass as many arguments as the native takes (out arguments aren't passed). Extra
   arguments are ignored by Roam and missing ones become 0, so a mismatch is a warning, not an error.
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
ROAM = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(REPO)

LUA_STD = set('''assert collectgarbage dofile error getmetatable ipairs load loadfile next pairs pcall print rawequal
rawget rawlen rawset require select setmetatable tonumber tostring type xpcall _G _VERSION coroutine debug io math os
package string table utf8'''.split())


def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def natives():
    text = read(os.path.join(ROAM, 'roam-client-scripting', 'src', 'natives_gen.rs'))
    out = {}
    for m in re.finditer(r'Info \{ name: "([^"]+)", hash: 0x[0-9A-Fa-f]+, args: \d+, rets: \d+, params: &\[([^\]]*)\], '
                         r'ret: Ret::\w+, typed: (\w+), task: ([^}]*)\}', text):
        params = [p.strip() for p in m.group(2).split(',') if p.strip()]
        inputs = [p for p in params if not p.startswith('Out')]
        # A Vector3 parameter can also take three numbers: arity is then a range.
        vec = sum(1 for p in inputs if p == 'Vector3')
        out[m.group(1)] = (len(inputs), len(inputs) + 2 * vec, m.group(3) == 'true')
    return out


def defined(text):
    """Global names a Lua file defines: `function Name`, `Name = ...` and `A, B = ...` at the start of a line."""
    names = set(re.findall(r'^\s*function\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(', text, re.M))
    for m in re.finditer(r'^([A-Za-z_][A-Za-z0-9_]*(?:\s*,\s*[A-Za-z_][A-Za-z0-9_]*)*)\s*=[^=]', text, re.M):
        names.update(n.strip() for n in m.group(1).split(','))
    # Names set through _G['Name'] or loops over name lists (citizen.lua's entity RPCs).
    names.update(re.findall(r"_G\[\s*'([A-Za-z_][A-Za-z0-9_]*)'\s*\]", text))
    for block in re.findall(r'for\s+_,\s*name\s+in\s+ipairs\(\s*\{(.*?)\}\s*\)', text, re.S):
        names.update(re.findall(r"'([A-Za-z_][A-Za-z0-9_]*)'", block))
    return names


def strip(text):
    """The code with comments and string contents blanked (same length, so offsets and lines stay)."""
    out = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if text.startswith('--', i):
            m = re.match(r'--\[(=*)\[', text[i:])
            if m:
                end = text.find(']' + m.group(1) + ']', i)
                end = n if end < 0 else end + len(m.group(1)) + 2
            else:
                end = text.find('\n', i)
                end = n if end < 0 else end
            out.append(re.sub(r'[^\n]', ' ', text[i:end]))
            i = end
        elif c in '\'"':
            j = i + 1
            while j < n and text[j] != c:
                j += 2 if text[j] == '\\' else 1
            out.append(c + ' ' * (j - i - 1) + c)
            i = j + 1
        elif text.startswith('[[', i) or re.match(r'\[=+\[', text[i:]):
            m = re.match(r'\[(=*)\[', text[i:])
            end = text.find(']' + m.group(1) + ']', i)
            end = n if end < 0 else end + len(m.group(1)) + 2
            out.append(re.sub(r'[^\n]', ' ', text[i:end]))
            i = end
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def args_of(code, start):
    """The number of top-level arguments in the call whose '(' is at `start`, or None."""
    depth, count, empty, i = 0, 1, True, start
    while i < len(code):
        c = code[i]
        if c in '([{':
            depth += 1
            if depth > 1:
                empty = False
        elif c in ')]}':
            depth -= 1
            if depth == 0:
                return 0 if empty else count
        elif c == ',' and depth == 1:
            count += 1
        elif depth >= 1 and not c.isspace():
            empty = False
        i += 1
    return None


def main():
    errors = warnings = 0
    files = []
    for root, dirs, names in os.walk(REPO):
        dirs[:] = [d for d in dirs if d not in ('.git', 'target', 'node_modules')]
        files += [os.path.join(root, n) for n in names if n.endswith('.lua')]
    files.sort()

    exe = os.path.join(HERE, 'luaparse', 'target', 'release', 'luaparse.exe' if os.name == 'nt' else 'luaparse')
    if os.path.exists(exe):
        r = subprocess.run([exe] + files, capture_output=True, text=True)
        if r.returncode != 0:
            print(r.stdout.strip())
            errors += r.stdout.count('\n') + 1
        else:
            print('syntax: %d files compile as Lua 5.4' % len(files))
    else:
        print('syntax: skipped (build tools/luaparse first)')

    nat = natives()
    client_rt = read(os.path.join(ROAM, 'roam-client-scripting', 'src', 'citizen_client.lua'))
    nativeui = read(os.path.join(ROAM, 'roam-client-scripting', 'src', 'nativeui.lua'))
    server_rt = read(os.path.join(ROAM, 'roam-scripting', 'Roam.Scripting', 'Lua', 'citizen.lua'))
    rel = lambda p: os.path.relpath(p, REPO).replace('\\', '/')
    shared = [f for f in files if rel(f).startswith('shared/')]
    client = [f for f in files if rel(f).startswith('client/')]
    server = [f for f in files if rel(f).startswith('server/')]
    own = set()
    for f in shared + client + server:
        own |= defined(read(f))
    client_names = set(nat) | defined(client_rt) | defined(nativeui) | LUA_STD | own
    server_names = defined(server_rt) | LUA_STD | own

    call = re.compile(r'(?<![\w.:])([A-Z_][A-Za-z0-9_]*)\s*\(')
    for f in shared + client + server:
        side = 'server' if f in server else 'client'
        code = strip(read(f))
        locals_ = set(re.findall(r'\blocal\s+function\s+([A-Za-z_]\w*)', code))
        locals_ |= set(re.findall(r'\blocal\s+([A-Za-z_]\w*)', code))
        for m in call.finditer(code):
            name = m.group(1)
            before = code[max(0, m.start() - 9):m.start()]
            if before.rstrip().endswith('function') or name in locals_:
                continue
            line = code.count('\n', 0, m.start()) + 1
            sides = ['client', 'server'] if f in shared else [side]
            for s in sides:
                known = client_names if s == 'client' else server_names
                if name not in known:
                    # Shared files guard side-specific calls with IsDuplicityVersion(); only warn there.
                    if f in shared:
                        print('%s:%d: warning: %s is not a %s function' % (rel(f), line, name, s))
                        warnings += 1
                    else:
                        print('%s:%d: error: %s is not a %s function' % (rel(f), line, name, s))
                        errors += 1
            if side == 'client' and f not in shared and name in nat and name not in defined(client_rt):
                lo, hi, typed = nat[name]
                n = args_of(code, m.end() - 1)
                if typed and n is not None and not (lo <= n <= hi):
                    # A trailing call or ... can expand to several values.
                    print('%s:%d: warning: %s takes %d argument(s), given %d' % (rel(f), line, name, lo, n))
                    warnings += 1
    print('names: %d error(s), %d warning(s) over %d files' % (errors, warnings, len(files)))
    sys.exit(1 if errors else 0)


if __name__ == '__main__':
    main()
