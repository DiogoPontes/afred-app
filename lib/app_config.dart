/// Configurações de execução do Alfred.
const bool kAlfredRecoveryMode = bool.fromEnvironment(
  'ALFRED_RECOVERY_MODE',
  defaultValue: false,
);

/// Ativa uma importação pontual e conservadora dos registros Hive locais
/// ausentes no Supabase. Nunca substitui chaves já existentes.
const bool kAlfredCloudRecoveryImport = bool.fromEnvironment(
  'ALFRED_CLOUD_RECOVERY_IMPORT',
  defaultValue: false,
);
