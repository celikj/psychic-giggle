export function parsePropertyList(text) {
  const tags = [...text.matchAll(/<(\/?)([a-z]+)\s*(\/?)>/g)].map((m) => ({
    closing: m[1] === '/',
    selfClosing: m[3] === '/',
    name: m[2],
    end: m.index + m[0].length,
  }));
  let index = 0;
  const at = (name) => tags[index].name === name && tags[index].closing;
  function value() {
    const tag = tags[index++];
    if (tag.closing) throw new Error(`unexpected </${tag.name}>`);
    if (tag.name === 'true') return true;
    if (tag.name === 'false') return false;
    if (tag.selfClosing) return tag.name === 'array' ? [] : {};
    if (tag.name === 'string') {
      const close = text.indexOf('</string>', tag.end);
      index += 1;
      return text.slice(tag.end, close);
    }
    if (tag.name === 'array') {
      const items = [];
      while (!at('array')) items.push(value());
      index += 1;
      return items;
    }
    if (tag.name === 'dict') {
      const out = {};
      while (!at('dict')) {
        const keyTag = tags[index++];
        if (keyTag.name !== 'key') throw new Error('a dict holds key and value in turn');
        const close = text.indexOf('</key>', keyTag.end);
        index += 1;
        out[text.slice(keyTag.end, close)] = value();
      }
      index += 1;
      return out;
    }
    throw new Error(`unknown element <${tag.name}>`);
  }
  return value();
}
