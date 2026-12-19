\set QUIET 1
\pset tuples_only on
\pset format unaligned
-- Helper: run a statement and report PASS if it raises an error
create function public.expect_error(stmt text) returns text language plpgsql as $$
begin execute stmt; return 'FAIL (no error)';
exception when others then return 'PASS (' || left(sqlerrm, 70) || ')'; end $$;
grant execute on function public.expect_error(text) to anon, authenticated;

-- ── setup as the database owner (bypasses RLS) ──
insert into auth.users (id) values ('aaaaaaaa-0000-0000-0000-000000000001'),('bbbbbbbb-0000-0000-0000-000000000002');
update profiles set first_name = 'Alice' where id = 'aaaaaaaa-0000-0000-0000-000000000001';
update profiles set first_name = 'Bob'   where id = 'bbbbbbbb-0000-0000-0000-000000000002';
insert into bodyweight_log (user_id,bodyweight,unit) values ('aaaaaaaa-0000-0000-0000-000000000001',180,'lbs'),('bbbbbbbb-0000-0000-0000-000000000002',90,'kg');
insert into exercises (id,user_id,name,equipment,exercise_type,weight_increment,rep_range_min,rep_range_max) values
 ('e0000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001','Squat','Barbell','Compound',10,6,10),
 ('e0000000-0000-0000-0000-00000000000b','bbbbbbbb-0000-0000-0000-000000000002','Bench','Barbell','Compound',5,6,10);
insert into workouts (id,user_id,title,performed_on) values
 ('f0000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001','A legs','2026-12-01'),
 ('f0000000-0000-0000-0000-00000000000b','bbbbbbbb-0000-0000-0000-000000000002','B chest','2026-12-01');
insert into workout_exercises (id,user_id,workout_id,exercise_id) values
 ('c0000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001','f0000000-0000-0000-0000-00000000000a','e0000000-0000-0000-0000-00000000000a'),
 ('c0000000-0000-0000-0000-00000000000b','bbbbbbbb-0000-0000-0000-000000000002','f0000000-0000-0000-0000-00000000000b','e0000000-0000-0000-0000-00000000000b');
insert into sets (id,user_id,workout_exercise_id,set_number,weight,weight_unit,reps) values
 ('50000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001','c0000000-0000-0000-0000-00000000000a',1,225,'lbs',8),
 ('50000000-0000-0000-0000-00000000000b','bbbbbbbb-0000-0000-0000-000000000002','c0000000-0000-0000-0000-00000000000b',1,100,'kg',8);

\set asA 'set local role authenticated; select set_config(''request.jwt.claim.sub'',''aaaaaaaa-0000-0000-0000-000000000001'',true) \\g /dev/null'

\echo '── READ ISOLATION ──'
begin; :asA
select 'R1 A sees only own rows in all 6 tables: ' || case when
  (select count(*) from profiles)=1 and (select count(*) from bodyweight_log)=1 and (select count(*) from exercises)=1 and
  (select count(*) from workouts)=1 and (select count(*) from workout_exercises)=1 and (select count(*) from sets)=1 and
  not exists (select 1 from profiles where first_name='Bob') and not exists (select 1 from workouts where title='B chest')
  then 'PASS' else 'FAIL' end;
select 'R2 A looks up B''s workout by its exact id: ' || case when count(*)=0 then 'PASS (invisible)' else 'FAIL' end from workouts where id='f0000000-0000-0000-0000-00000000000b';
commit;

\echo '── WRITE ISOLATION ──'
begin; :asA
with x as (update workouts set title='hacked' where id='f0000000-0000-0000-0000-00000000000b' returning 1) select 'W1 A edits B''s workout title: ' || case when count(*)=0 then 'PASS (0 rows changed)' else 'FAIL' end from x;
with x as (delete from sets where id='50000000-0000-0000-0000-00000000000b' returning 1) select 'W2 A deletes B''s set: '         || case when count(*)=0 then 'PASS (0 rows deleted)' else 'FAIL' end from x;
with x as (update profiles set first_name='hacked' where id='bbbbbbbb-0000-0000-0000-000000000002' returning 1) select 'W3 A edits B''s profile: '       || case when count(*)=0 then 'PASS (0 rows changed)' else 'FAIL' end from x;
with x as (delete from bodyweight_log returning 1) select 'W4 A deletes ALL bodyweight rows: ' || case when count(*)=1 then 'PASS (only A''s 1 row)' else 'FAIL' end from x;
commit;

\echo '── IMPERSONATION ──'
begin; :asA
select 'I1 A inserts a workout in B''s name: ' || expect_error($$insert into workouts (user_id,title,performed_on) values ('bbbbbbbb-0000-0000-0000-000000000002','fake','2026-12-02')$$);
select 'I2 A hands own workout over to B: '   || expect_error($$update workouts set user_id='bbbbbbbb-0000-0000-0000-000000000002' where id='f0000000-0000-0000-0000-00000000000a'$$);
select 'I3 A adds B''s exercise to own workout: ' || expect_error($$insert into workout_exercises (workout_id,exercise_id) values ('f0000000-0000-0000-0000-00000000000a','e0000000-0000-0000-0000-00000000000b')$$);
select 'I4 A adds a set to B''s workout exercise: ' || expect_error($$insert into sets (workout_exercise_id,set_number,weight,weight_unit,reps) values ('c0000000-0000-0000-0000-00000000000b',2,1,'kg',1)$$);
select 'I5 A creates a second profile: '      || expect_error($$insert into profiles (id) values (gen_random_uuid())$$);
commit;

\echo '── NORMAL USE STILL WORKS ──'
begin; :asA
insert into workouts (title,performed_on) values ('A new day','2026-12-03');
select 'N1 A adds a workout without giving user_id (auto-filled): ' || case when user_id='aaaaaaaa-0000-0000-0000-000000000001' then 'PASS' else 'FAIL' end from workouts where title='A new day';
with x as (update profiles set theme='dark' returning 1) select 'N2 A edits own profile: ' || case when count(*)=1 then 'PASS' else 'FAIL' end from x;
with x as (delete from profiles returning 1) select 'N3 A deletes own profile directly: ' || case when count(*)=0 then 'PASS (not allowed; delete the account instead)' else 'FAIL' end from x;
commit;

\echo '── NOT SIGNED IN ──'
begin; set local role anon;
select 'X1 anonymous visitor reads workouts: ' || expect_error('select * from workouts');
select 'X2 anonymous visitor reads profiles: ' || expect_error('select * from profiles');
commit;

\echo '── AFTERMATH (checked as owner) ──'
select 'Z1 B''s data untouched: ' || case when (select title from workouts where id='f0000000-0000-0000-0000-00000000000b')='B chest'
  and exists (select 1 from sets where id='50000000-0000-0000-0000-00000000000b') and (select first_name from profiles where id='bbbbbbbb-0000-0000-0000-000000000002')='Bob'
  and (select count(*) from bodyweight_log where user_id='bbbbbbbb-0000-0000-0000-000000000002')=1 then 'PASS' else 'FAIL' end;
