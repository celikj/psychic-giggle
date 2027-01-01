import pathlib
import sys

store, added, replaced, target = (pathlib.Path(p) for p in sys.argv[1:5])
words = lambda text: " ".join(text.split())
now = store.read_text(encoding="utf-8").strip() if store.exists() else ""
if not now:
    sys.exit("No review note in App Store Connect to add to; nothing written.")
wanted = [p.strip() for p in added.read_text(encoding="utf-8").split("\n\n") if p.strip()]
outdated = [p.strip() for p in replaced.read_text(encoding="utf-8").split("\n\n") if p.strip()]
note = now
dropped = 0
for paragraph in outdated:
    successor = next(p for p in wanted if p.split(":")[0] == paragraph.split(":")[0])
    if paragraph in note:
        note = note.replace(paragraph, successor)
        dropped += 1
    elif words(paragraph) in words(note):
        sys.exit("An outdated paragraph is there with other line breaks; nothing written.")
missing = [p for p in wanted if words(p) not in words(note)]
note = "\n\n".join([note, *missing])
if len(note) > 4000:
    sys.exit(f"The review note would be {len(note)} characters; the limit is 4000.")
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(note + "\n", encoding="utf-8")
print(f"Review note: {len(now)} characters now, {dropped} paragraph(s) replaced, {len(missing)} added at the end, {len(note)} after, {sum(words(p) in words(note) for p in wanted)} of {len(wanted)} paragraphs of this version in it.")
