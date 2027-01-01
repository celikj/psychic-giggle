import pathlib
import sys

store, added, target = (pathlib.Path(p) for p in sys.argv[1:4])
words = lambda text: " ".join(text.split())
now = store.read_text(encoding="utf-8").strip() if store.exists() else ""
if not now:
    sys.exit("No review note in App Store Connect to add to; nothing written.")
missing = [p.strip() for p in added.read_text(encoding="utf-8").split("\n\n") if p.strip() and words(p) not in words(now)]
note = "\n\n".join([now, *missing])
if len(note) > 4000:
    sys.exit(f"The review note would be {len(note)} characters; the limit is 4000.")
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(note + "\n", encoding="utf-8")
print(f"Review note: {len(now)} characters now, {len(missing)} paragraph(s) added at the end, {len(note)} after.")
