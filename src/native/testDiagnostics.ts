import {NativeModules} from 'react-native';

type TestDiagnosticsBridge = {
  logEvent: (event: string) => void;
};

/** Test-build only diagnostic event names; native code gates output at compile time. */
export function logOrvexTestEvent(event: string): void {
  const bridge = NativeModules.OrvexTestDiagnostics as TestDiagnosticsBridge | undefined;
  bridge?.logEvent(event);
}
