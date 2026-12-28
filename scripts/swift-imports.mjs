const ATTRIBUTE = String.raw`@\w+(?:\([^)]*\))?\s+`;
const KIND = String.raw`(?:typealias|struct|class|enum|protocol|let|var|func)\s+`;
const IMPORT = new RegExp(String.raw`^\s*(?:${ATTRIBUTE})*import\s+(?:${KIND})?([A-Za-z_]\w*)`);

function stripComments(text) {
  let out = '';
  let depth = 0;
  let inString = false;
  for (let i = 0; i < text.length; i++) {
    const two = text.slice(i, i + 2);
    if (depth > 0) {
      if (two === '/*') { depth++; i++; }
      else if (two === '*/') { depth--; i++; }
      else if (text[i] === '\n') out += '\n';
      continue;
    }
    if (inString) {
      out += text[i];
      if (text[i] === '\\') { out += text[i + 1] ?? ''; i++; }
      else if (text[i] === '"' || text[i] === '\n') inString = false;
      continue;
    }
    if (two === '/*') { depth = 1; i++; continue; }
    if (two === '//') {
      while (i < text.length && text[i] !== '\n') i++;
      out += '\n';
      continue;
    }
    if (text[i] === '"') inString = true;
    out += text[i];
  }
  return out;
}

export function swiftImports(text) {
  const modules = new Set();
  for (const line of stripComments(text).split('\n')) {
    for (const statement of line.split(';')) {
      const match = IMPORT.exec(statement);
      if (match) modules.add(match[1]);
    }
  }
  return modules;
}
