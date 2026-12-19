"""Verify the fork preserves the original tree and all pinned dependency files."""
from pathlib import Path
import subprocess

base = "4334a025cfdfcbf10ed5d98d5f07914797e7c19f"

def git(root,*args):
    return subprocess.check_output(["git","-C",str(root),*args])

def audit(root, revision):
    total = 0
    for row in git(root,"ls-tree","-rz",revision).split(b"\0"):
        if not row:
            continue
        meta, name = row.split(b"\t",1)
        mode, kind, oid = meta.split()
        path = root / name.decode()
        if kind == b"commit":
            if git(path,"rev-parse","HEAD").strip()!=oid:
                raise RuntimeError(f"Wrong revision in {path}")
            if git(path,"status","--porcelain","--untracked-files=no"):
                raise RuntimeError(f"Modified dependency {path}")
            count = audit(path,"HEAD")
            print(path,count)
            total += count
        elif path.is_file() or path.is_symlink():
            total += 1
        else:
            raise RuntimeError(f"Missing file {path}")
    return total

if __name__=="__main__":
    if git(".","diff","--no-renames","--diff-filter=D","--name-only",base,"HEAD"):
        raise RuntimeError("The fork deleted paths from the source repository")
    print("Original files present, including dependencies:",audit(Path("."),base))
