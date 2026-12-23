/// Configurações de execução do Alfred.
const bool kAlfredRecoveryMode = bool.fromEnvironment(
  'ALFRED_RECOVERY_MODE',
  defaultValue: false,
);
