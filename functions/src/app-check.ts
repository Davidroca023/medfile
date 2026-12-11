/**
 * App Check en las callable (D24, D42). Se exige siempre, salvo que el proyecto lo apague a propósito
 * con APP_CHECK_ENFORCE=off en functions/.env.<proyecto> (por ejemplo, en observación antes de
 * registrar Play Integrity). Así un proyecto sin archivo .env —como medfile-prod hoy— no queda abierto.
 */
export function appCheckEnforced(flag: string | undefined): boolean {
  return (flag ?? '').trim().toLowerCase() !== 'off';
}
