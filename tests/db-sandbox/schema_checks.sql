\set ON_ERROR_STOP 0
\set QUIET 1
insert into auth.users (id,email) values ('aaaaaaaa-0000-0000-0000-000000000001','a@x'),('bbbbbbbb-0000-0000-0000-000000000002','b@x');
\echo '--- T1 signup trigger created profiles (expect 2)'
select count(*) from profiles;
\set A '''aaaaaaaa-0000-0000-0000-000000000001'''
\set B '''bbbbbbbb-0000-0000-0000-000000000002'''
insert into exercises (id,user_id,name,equipment,exercise_type,weight_increment,rep_range_min,rep_range_max) values ('e0000000-0000-0000-0000-00000000000a',:A,'Squat','Barbell','Compound',10,6,10);
insert into workouts (id,user_id,title,performed_on) values ('f0000000-0000-0000-0000-00000000000a',:A,'Leg day','2026-12-01'),('f0000000-0000-0000-0000-00000000000b',:B,'B day','2026-12-01');
insert into workout_exercises (id,user_id,workout_id,exercise_id) values ('c0000000-0000-0000-0000-00000000000a',:A,'f0000000-0000-0000-0000-00000000000a','e0000000-0000-0000-0000-00000000000a');
insert into sets (user_id,workout_exercise_id,set_number,weight,weight_unit,reps) values (:A,'c0000000-0000-0000-0000-00000000000a',1,225,'lbs',8),(:A,'c0000000-0000-0000-0000-00000000000a',2,225,'lbs',7),(:A,'c0000000-0000-0000-0000-00000000000a',3,0,'lbs',0);
\echo '--- T2 negative weight (expect ERROR)'
insert into sets (user_id,workout_exercise_id,set_number,weight,weight_unit,reps) values (:A,'c0000000-0000-0000-0000-00000000000a',9,-5,'lbs',5);
\echo '--- T3 rep min > max (expect ERROR)'
insert into exercises (user_id,name,equipment,exercise_type,weight_increment,rep_range_min,rep_range_max) values (:A,'Curl','Dumbbell','Isolation',5,12,8);
\echo '--- T4 duplicate name " squat " for same user (expect ERROR)'
insert into exercises (user_id,name,equipment,exercise_type,weight_increment,rep_range_min,rep_range_max) values (:A,' squat ','Barbell','Compound',10,6,10);
\echo '--- T5 same name for a different user (expect OK, INSERT)'
\set QUIET 0
insert into exercises (user_id,name,equipment,exercise_type,weight_increment,rep_range_min,rep_range_max) values (:B,'Squat','Barbell','Compound',10,6,10);
\set QUIET 1
\echo '--- T6 user B links own workout to user A exercise (expect ERROR, foreign key)'
insert into workout_exercises (user_id,workout_id,exercise_id) values (:B,'f0000000-0000-0000-0000-00000000000b','e0000000-0000-0000-0000-00000000000a');
\echo '--- T7 delete exercise used in a workout (expect ERROR, restrict)'
delete from exercises where id='e0000000-0000-0000-0000-00000000000a';
\echo '--- T8 end before start (expect ERROR)'
insert into workouts (user_id,title,performed_on,started_at,ended_at) values (:A,'x','2026-12-02','2026-12-02 10:00Z','2026-12-02 09:00Z');
\echo '--- T9 bad unit (expect ERROR)'
insert into sets (user_id,workout_exercise_id,set_number,weight,weight_unit,reps) values (:A,'c0000000-0000-0000-0000-00000000000a',9,5,'stone',5);
\echo '--- T10 delete set 1 then renumber in one transaction (expect 1,2)'
begin; delete from sets where set_number=1; update sets set set_number=set_number-1 where workout_exercise_id='c0000000-0000-0000-0000-00000000000a'; commit;
select string_agg(set_number::text, ',' order by set_number) from sets;
\echo '--- T11 set_type defaults to working (expect working)'
select distinct set_type from sets;
\echo '--- T12 updated_at changes on update (expect t)'
select updated_at as before from workouts where title='Leg day' \gset
select pg_sleep(0.01); update workouts set subtitle='heavy' where title='Leg day';
select updated_at > :'before' from workouts where title='Leg day';
\echo '--- T13 RLS locked: logged-in user A sees 0 rows everywhere (expect 0|0|0|0|0|0)'
begin; set local role authenticated; select set_config('request.jwt.claim.sub','aaaaaaaa-0000-0000-0000-000000000001',true) \g /dev/null
select (select count(*) from profiles)||'|'||(select count(*) from bodyweight_log)||'|'||(select count(*) from exercises)||'|'||(select count(*) from workouts)||'|'||(select count(*) from workout_exercises)||'|'||(select count(*) from sets);
rollback;
\echo '--- T14 delete workout cascades to its exercises and sets (expect 0|0)'
delete from workouts where title='Leg day';
select (select count(*) from workout_exercises)||'|'||(select count(*) from sets);
\echo '--- T15 delete account A removes ALL of A''s data (expect profiles=1, A rows=0)'
delete from auth.users where id=:A;
select (select count(*) from profiles)||' | A rows: '||((select count(*) from exercises where user_id=:A)+(select count(*) from workouts where user_id=:A));
