import { describe, it, expect } from 'vitest';
import { swiftImports } from './swift-imports.mjs';

describe('swiftImports', () => {
  it('finds a plain import', () => {
    expect([...swiftImports('import Foundation\nimport ManagedSettings\n')]).toEqual(['Foundation', 'ManagedSettings']);
  });

  it('finds the other ways Swift spells an import', () => {
    const text = [
      '@preconcurrency import ManagedSettings',
      '@_exported import DeviceActivity',
      '@testable import FamilyControls',
      '@_implementationOnly import ManagedSettingsUI',
      'import struct Capacitor.CAPPluginCall',
      'import Foundation // a trailing comment',
      '  import SwiftUI; import Combine',
      '@available(iOS 17, *) import WidgetKit',
    ].join('\n');
    expect([...swiftImports(text)].sort()).toEqual(
      ['Capacitor', 'Combine', 'DeviceActivity', 'FamilyControls', 'Foundation', 'ManagedSettings', 'ManagedSettingsUI', 'SwiftUI', 'WidgetKit'],
    );
  });

  it('ignores comments, strings and lookalikes', () => {
    const text = [
      '// import ManagedSettings',
      '/* import FamilyControls',
      '   /* nested */ import DeviceActivity */',
      'let s = "import Capacitor"',
      'let importer = 1',
      'func importManagedSettings() {}',
      'importFoo()',
    ].join('\n');
    expect([...swiftImports(text)]).toEqual([]);
  });

  it('keeps a module name whole', () => {
    expect([...swiftImports('import ManagedSettingsUI')]).toEqual(['ManagedSettingsUI']);
    expect(swiftImports('import ManagedSettingsUI').has('ManagedSettings')).toBe(false);
  });
});
