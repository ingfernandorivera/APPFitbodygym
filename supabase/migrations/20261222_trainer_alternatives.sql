begin;
create table public.trainer_exercise_alternatives (
  exercise_id text not null,
  alternative_id text not null check (alternative_id <> exercise_id),
  primary key (exercise_id, alternative_id)
);
alter table public.trainer_exercise_alternatives enable row level security;
revoke all on public.trainer_exercise_alternatives from anon, authenticated;
grant select, insert, delete on public.trainer_exercise_alternatives to authenticated;
create policy read_alternatives on public.trainer_exercise_alternatives for select to authenticated using (true);
create policy add_alternatives on public.trainer_exercise_alternatives for insert to authenticated
with check (auth.jwt()->'app_metadata'->'trainer' = 'true'::jsonb);
create policy remove_alternatives on public.trainer_exercise_alternatives for delete to authenticated
using (auth.jwt()->'app_metadata'->'trainer' = 'true'::jsonb);
commit;
