# SPDX-License-Identifier: GPL-2.0-or-later
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import subprocess, sys

root = Path(__file__).resolve().parents[1]
baseline = '26c14f051c7a51a276079e0c9c557e83cb0aa1d2'
archive = Path(sys.argv[1]).resolve()
if (root/'.git').exists():
    subprocess.run(['git','archive','--format=zip','--prefix=DevCpp/','-o',archive,baseline],cwd=root,check=True)
    sources = root/'macOS'
else:
    sources = root
with ZipFile(archive,'a',compression=ZIP_DEFLATED) as z:
    for f in sources.rglob('*'):
        if not f.is_file() or 'build' in f.relative_to(sources).parts or f.name == '.DS_Store' or f.suffix == '.dmg':
            continue
        z.write(f,'DevCpp/'+str(f.relative_to(root)))

# git archive uses the upstream commit for the original source tree. Replace
# its READMEs with the port overview and retain the upstream README separately.
updated = archive.with_suffix(archive.suffix + '.updated')
with ZipFile(archive, 'r') as old, ZipFile(updated, 'w', compression=ZIP_DEFLATED) as new:
    for item in old.infolist():
        if item.filename in ('DevCpp/README.md', 'DevCpp/README-Windows.md', 'DevCpp/README.zh-CN.md'):
            continue
        new.writestr(item, old.read(item.filename))
    new.write(root/'README.md', 'DevCpp/README.md')
    new.write(root/'README-Windows.md', 'DevCpp/README-Windows.md')
    new.write(root/'README.zh-CN.md', 'DevCpp/README.zh-CN.md')
updated.replace(archive)
