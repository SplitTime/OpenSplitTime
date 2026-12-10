with applicants as (
                   select organization_id,
                          person_id,
                          any_value(external_id) as external_id,
                          any_value(gender)      as gender
                   from historical_facts
                   where kind = 11
                     and year = 2026
                   group by organization_id, person_id
                   ),

     bear_efforts as (
                   select event_groups.organization_id,
                          efforts.person_id,
                          extract(year from events.scheduled_start_time) as year,
                          efforts.started,
                          efforts.finished
                   from efforts
                            join events on events.id = efforts.event_id
                            join event_groups on event_groups.id = events.event_group_id
                   where (event_groups.organization_id, efforts.person_id) in (select organization_id, person_id from applicants)
                   ),

     finishers as (
                   select distinct organization_id, person_id
                   from bear_efforts
                   where finished
                   ),

     starters_2026 as (
                   select distinct organization_id, person_id
                   from bear_efforts
                   where started
                     and year = 2026
                   ),

     applicants_2025 as (
                   select distinct organization_id, person_id
                   from historical_facts
                   where kind = 11
                     and year = 2025
                     and person_id is not null
                   ),

     all_flags as (
                   select applicants.organization_id,
                          applicants.person_id,
                          applicants.external_id,
                          applicants.gender,
                          finishers.person_id is not null       as finisher,
                          applicants_2025.person_id is not null as applied_2026_lottery,
                          starters_2026.person_id is not null   as started_2026
                   from applicants
                            left join finishers using (organization_id, person_id)
                            left join applicants_2025 using (organization_id, person_id)
                            left join starters_2026 using (organization_id, person_id)
                   )

select row_number() over (order by organization_id, person_id) as id,
       organization_id,
       person_id,
       external_id,
       gender,
       'Full Pool'                                               as division,
       finisher,
       applied_2026_lottery,
       started_2026,
       (
           case when finisher then 2 else 1 end
               * case when applied_2026_lottery and not started_2026 then 2 else 1 end
           )::int                                                as ticket_count
from all_flags;
