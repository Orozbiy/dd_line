-- Сатуучунун чалуу режими:
--   'direct'  — кардар түз чалат (демейки)
--   'request' — кардар өтүнүч жиберет, сатуучу кабыл алат
alter table public.profiles
  add column if not exists call_mode text not null default 'direct';

alter table public.profiles
  drop constraint if exists profiles_call_mode_check;
alter table public.profiles
  add constraint profiles_call_mode_check
  check (call_mode in ('direct', 'request'));
