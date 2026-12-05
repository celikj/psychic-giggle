/**
 * The real usePersisted on real React 18 (react-dom, optionally under
 * StrictMode), for e2e/persisted-react.spec.ts. The store module is
 * swapped for ./fakeStore.ts when the spec bundles this file.
 */
import { StrictMode, useEffect } from 'react';
import { createRoot } from 'react-dom/client';
import { usePersisted } from '../../src/hooks/usePersisted';

type Setter = (v: string | ((p: string) => string)) => void;

/** Reacts to the parent's `v1` by setting `v2`. A child's effects run before its parent's, so this lands while the parent's write of `v1` is still pending. */
function Child({ value, set }: { value: string; set: Setter }) {
  useEffect(() => {
    if (value === 'v1') set('v2');
  }, [value, set]);
  return null;
}

function Probe({ withChild }: { withChild: boolean }) {
  const [value, set, hydrated] = usePersisted('tl_probe', 'v0');
  (window as unknown as { __set: Setter }).__set = set;
  return (
    <>
      {withChild && <Child value={value} set={set} />}
      <span id="value">{value}</span>
      <span id="hydrated">{String(hydrated)}</span>
    </>
  );
}

(window as unknown as { __mount: (strict: boolean, withChild: boolean) => void }).__mount = (strict, withChild) => {
  const app = <Probe withChild={withChild} />;
  createRoot(document.getElementById('root')!).render(strict ? <StrictMode>{app}</StrictMode> : app);
};
