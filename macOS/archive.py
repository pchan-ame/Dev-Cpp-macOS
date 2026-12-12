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
