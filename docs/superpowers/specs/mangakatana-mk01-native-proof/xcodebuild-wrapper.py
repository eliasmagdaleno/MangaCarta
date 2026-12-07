#!/usr/bin/python3
import datetime
import json
import os
import pathlib
import sys

root = pathlib.Path('/Users/eliasmagdaleno/orca/workspaces/Manga-Reader/mangakatana-engine')
real = '/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild'
args = [real, '-parallel-testing-enabled', 'YES'] + sys.argv[1:]
disk = os.statvfs(root)
available = disk.f_bavail * disk.f_frsize
entry = {'utc': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'argv': args, 'availableBytes': available}
with (root / '.validation/mk01-proof/compact/mutation-command-audit.jsonl').open('a') as output:
    output.write(json.dumps(entry) + '\n')
print('MangaKatana validation: parallel testing YES; free disk %.2f GiB' % (available / 1024**3), flush=True)
if available < 6 * 1024**3:
    print('MangaKatana validation stopped: disk below 6 GiB; coordinator action required.', file=sys.stderr)
    sys.exit(78)
os.execv(real, args)
