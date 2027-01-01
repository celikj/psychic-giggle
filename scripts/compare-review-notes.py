import hashlib
import pathlib
import sys

store, repo = (pathlib.Path(p) for p in sys.argv[1:3])
words = lambda p: " ".join(p.read_text(encoding="utf-8").split()) if p.exists() else ""
old, new = words(store), words(repo)
parts = [" ".join(p.split()) for p in (store.read_text(encoding="utf-8") if store.exists() else "").split("\n") if p.strip()]
unknown = [p for p in parts if p not in new]
print(f"Review notes: {'the same' if old == new else 'different'}; App Store Connect has {len(old)} characters, the repo {len(new)}; {len(unknown)} of {len(parts)} paragraphs there are not in the repo's ({sum(map(len, unknown))} characters).")
for p in parts:
    print(f"  paragraph of {len(p)} characters, {'in' if p in new else 'not in'} the repo's, {hashlib.sha256(p.encode()).hexdigest()[:16]}")
