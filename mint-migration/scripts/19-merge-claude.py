# Called by 19-logged-out.sh: python3 -I 19-merge-claude.py OLDHOME NEWHOME
# Adds entries from the old Claude settings that the new ones do not have.
# Never touches logins and never prints values.
import json, os, sys
O, N = sys.argv[1:3]
def load(p):
    with open(p) as f: return json.load(f)
def save(p, d):
    t = p + '.merge-tmp'
    with os.fdopen(os.open(t, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), 'w') as f: json.dump(d, f, indent=2)
    os.replace(t, p)
def add(new, old, key):
    have = new.setdefault(key, {}); n = 0
    for k, v in (old.get(key) or {}).items():
        if k not in have: have[k] = v; n += 1
    return n
a, b = load(O + '/.claude.json'), load(N + '/.claude.json')
print('project entries added:', add(b, a, 'projects'), ' MCP servers:', add(b, a, 'mcpServers'), ' repo paths:', add(b, a, 'githubRepoPaths'))
save(N + '/.claude.json', b)
C = '/.config/Claude/'
f = C + 'claude_desktop_config.json'; a, b = load(O + f), load(N + f)
print('app MCP servers added:', add(b, a, 'mcpServers')); save(N + f, b)
f = C + 'ccd-session-presets.json'; a = load(O + f); n = 0
# A new system may not have this file yet
b = load(N + f) if os.path.exists(N + f) else {**a, 'byAccount': {}}
for acc, v in a['byAccount'].items():
    w = b['byAccount'].setdefault(acc, v); ids = {x['id'] for x in w['presets']}
    if w is v: n += len(v['presets'])
    for x in v['presets']:
        if x['id'] not in ids: w['presets'].append(x); n += 1
print('session presets added:', n); save(N + f, b)
