class DuplicatePersonPairQuery < BaseQuery
  # An email or phone shared by more people than this is treated as unknown: it is more likely a
  # race director's contact entered for every entrant, or a placeholder, than a personal identifier.
  MAX_PEOPLE_SHARING_CONTACT = 3

  # Candidate pairs come from equi-joins (same last name and gender; same first name and state for
  # women who may have changed their last name; same full name with middle names shifted; same email;
  # same phone), so no person is compared against the whole table. The CASE then assigns each
  # candidate a tier, or none. A shared email or phone is at least a possible match unless the
  # birthdates conflict, since couples and parents entering for children often share contacts.
  # With the same last name and the same real birthdate too, it is strong whatever the first names,
  # which catches nicknames like Katie for Katherine; not definitive, since twins can share all three.
  #
  # The delete and the upsert run in one statement and see the same snapshot. They never touch the
  # same row: one removes pending pairs absent from found, the other writes pairs present in found.
  # Reviewed rows (dismissed, or merged and about to be deleted) are left alone by both, so a decision stays put.
  #
  # Two people with efforts in the same event are never the same person, whatever their tier.
  def self.scan
    <<~SQL.squish
      WITH effort_ages AS (
        SELECT efforts.person_id,
               ROUND(AVG(EXTRACT(EPOCH FROM (CURRENT_DATE - events.scheduled_start_time)) / 31557600 + efforts.age))::integer AS age
        FROM efforts
        JOIN events ON events.id = efforts.event_id
        WHERE efforts.person_id IS NOT NULL AND efforts.age IS NOT NULL
        GROUP BY efforts.person_id
      ),
      people_raw AS (
        SELECT people.id,
               people.gender,
               LOWER(REGEXP_REPLACE(people.first_name, '[^a-zA-Z]+', '', 'g')) AS first,
               LOWER(REGEXP_REPLACE(people.last_name, '[^a-zA-Z]+', '', 'g')) AS last,
               LOWER(REGEXP_REPLACE(people.first_name || people.last_name, '[^a-zA-Z0-9]+', '', 'g')) AS full_name,
               NULLIF(LOWER(TRIM(people.email)), '') AS email,
               CASE WHEN LENGTH(REGEXP_REPLACE(COALESCE(people.phone, ''), '[^0-9]+', '', 'g')) >= 10
                    THEN RIGHT(REGEXP_REPLACE(people.phone, '[^0-9]+', '', 'g'), 10)
               END AS phone,
               people.birthdate,
               NULLIF(UPPER(people.state_code), '') AS state_code,
               COALESCE(DATE_PART('year', AGE(people.birthdate))::integer, effort_ages.age) AS age
        FROM people
        LEFT JOIN effort_ages ON effort_ages.person_id = people.id
      ),
      people_norm AS (
        SELECT id, gender, first, last, full_name,
               CASE WHEN COUNT(*) OVER (PARTITION BY email) <= #{MAX_PEOPLE_SHARING_CONTACT} THEN email END AS email,
               CASE WHEN COUNT(*) OVER (PARTITION BY phone) <= #{MAX_PEOPLE_SHARING_CONTACT} THEN phone END AS phone,
               birthdate, state_code, age
        FROM people_raw
      ),
      candidates AS (
        SELECT a.id AS a_id, b.id AS b_id
        FROM people_norm a JOIN people_norm b ON b.last = a.last AND b.gender = a.gender AND b.id > a.id
        WHERE a.last <> ''
        UNION
        SELECT a.id, b.id
        FROM people_norm a JOIN people_norm b ON b.first = a.first AND b.state_code = a.state_code AND b.id > a.id
        WHERE a.gender = 1 AND b.gender = 1 AND a.first <> ''
        UNION
        SELECT a.id, b.id
        FROM people_norm a JOIN people_norm b ON b.full_name = a.full_name AND b.id > a.id
        WHERE a.full_name <> ''
        UNION
        SELECT a.id, b.id
        FROM people_norm a JOIN people_norm b ON b.email = a.email AND b.id > a.id
        UNION
        SELECT a.id, b.id
        FROM people_norm a JOIN people_norm b ON b.phone = a.phone AND b.id > a.id
      ),
      comparisons AS (
        SELECT c.a_id,
               c.b_id,
               (a.last = b.last AND a.gender = b.gender) AS same_last,
               (a.first <> '' AND a.first = b.first) AS same_first,
               (a.first <> '' AND b.first <> '' AND (STRPOS(a.first, b.first) > 0 OR STRPOS(b.first, a.first) > 0)) AS first_overlap,
               (a.first <> '' AND b.first <> '' AND
                 (LEVENSHTEIN(LEFT(a.first, 255), LEFT(b.first, 255)) <= LEAST(2, LEAST(LENGTH(a.first), LENGTH(b.first)) / 3)
                  OR DMETAPHONE(a.first) = DMETAPHONE(b.first))) AS first_similar,
               (a.gender = 1 AND b.gender = 1 AND a.first <> '' AND a.first = b.first AND a.state_code = b.state_code) AS same_first_and_state,
               (a.full_name = b.full_name) AS same_full_name,
               COALESCE(a.email = b.email OR a.phone = b.phone, FALSE) AS same_contact,
               COALESCE(a.email = b.email OR a.phone = b.phone OR a.birthdate = b.birthdate, FALSE) AS same_identifier,
               COALESCE(a.birthdate <> b.birthdate, FALSE) AS birthdate_conflict,
               COALESCE(a.birthdate = b.birthdate AND TO_CHAR(a.birthdate, 'MM-DD') NOT IN ('01-01', '12-31'), FALSE) AS same_real_birthdate,
               COALESCE(a.email <> b.email, FALSE) AS email_conflict,
               ABS(a.age - b.age) < 2 AS age_close
        FROM candidates c
        JOIN people_norm a ON a.id = c.a_id
        JOIN people_norm b ON b.id = c.b_id
      ),
      tiered AS (
        SELECT a_id,
               b_id,
               CASE
                 WHEN same_last AND first_overlap AND same_identifier AND NOT birthdate_conflict THEN 0
                 WHEN same_last AND same_contact AND same_real_birthdate THEN 1
                 WHEN same_contact AND NOT birthdate_conflict THEN 2
                 WHEN birthdate_conflict OR email_conflict THEN NULL
                 WHEN same_last AND same_first AND COALESCE(age_close, FALSE) THEN 1
                 WHEN same_last AND (first_overlap OR first_similar) AND COALESCE(age_close, TRUE) THEN 2
                 WHEN same_first_and_state AND COALESCE(age_close, FALSE) THEN 2
                 WHEN same_full_name AND COALESCE(age_close, TRUE) THEN 2
               END AS tier
        FROM comparisons
      ),
      found AS (
        SELECT a_id AS person_a_id, b_id AS person_b_id, tier
        FROM tiered
        WHERE tier IS NOT NULL
          AND NOT EXISTS (
            SELECT 1
            FROM efforts ea
            JOIN efforts eb ON eb.event_id = ea.event_id
            WHERE ea.person_id = tiered.a_id AND eb.person_id = tiered.b_id
          )
      ),
      removed AS (
        DELETE FROM duplicate_person_pairs
        WHERE status = 0
          AND NOT EXISTS (
            SELECT 1 FROM found
            WHERE found.person_a_id = duplicate_person_pairs.person_a_id
              AND found.person_b_id = duplicate_person_pairs.person_b_id
          )
        RETURNING 1
      ),
      upserted AS (
        INSERT INTO duplicate_person_pairs (person_a_id, person_b_id, tier, status, created_at, updated_at)
        SELECT person_a_id, person_b_id, tier, 0, NOW(), NOW() FROM found
        ON CONFLICT (person_a_id, person_b_id) DO UPDATE
          SET tier = EXCLUDED.tier, updated_at = EXCLUDED.updated_at
          WHERE duplicate_person_pairs.status = 0 AND duplicate_person_pairs.tier <> EXCLUDED.tier
        RETURNING (xmax = 0) AS inserted
      )
      SELECT (SELECT COUNT(*) FROM found) AS found,
             (SELECT COUNT(*) FROM upserted WHERE inserted) AS added,
             (SELECT COUNT(*) FROM removed) AS removed
    SQL
  end
end
