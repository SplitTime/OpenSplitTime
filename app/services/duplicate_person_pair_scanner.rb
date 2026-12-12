class DuplicatePersonPairScanner
  Result = Struct.new(:found, :added, :removed, keyword_init: true)

  def self.perform
    new.perform
  end

  def perform
    ActiveRecord::Base.transaction do
      connection.execute("DROP TABLE IF EXISTS found_duplicate_person_pairs")
      connection.execute("CREATE TEMP TABLE found_duplicate_person_pairs ON COMMIT DROP AS #{FIND_PAIRS_SQL}")
      found = connection.select_value("SELECT COUNT(*) FROM found_duplicate_person_pairs")
      removed = connection.exec_delete(REMOVE_STALE_PAIRS_SQL)
      added = connection.select_value(UPSERT_PAIRS_SQL)
      Result.new(found: found, added: added, removed: removed)
    end
  end

  delegate :connection, to: ActiveRecord::Base, private: true

  # Candidate pairs come from three equi-joins (same last name and gender; same first name and
  # state for women who may have changed their last name; same full name with middle names shifted),
  # so no person is compared against the whole table. The CASE then assigns each candidate a tier,
  # or none.
  FIND_PAIRS_SQL = <<~SQL.squish.freeze
    WITH effort_ages AS (
      SELECT efforts.person_id,
             ROUND(AVG(EXTRACT(EPOCH FROM (CURRENT_DATE - events.scheduled_start_time)) / 31557600 + efforts.age))::integer AS age
      FROM efforts
      JOIN events ON events.id = efforts.event_id
      WHERE efforts.person_id IS NOT NULL AND efforts.age IS NOT NULL
      GROUP BY efforts.person_id
    ),
    people_norm AS (
      SELECT people.id,
             people.gender,
             LOWER(REGEXP_REPLACE(people.first_name, '[^a-zA-Z]+', '', 'g')) AS first,
             LOWER(REGEXP_REPLACE(people.last_name, '[^a-zA-Z]+', '', 'g')) AS last,
             LOWER(REGEXP_REPLACE(people.first_name || people.last_name, '[^a-zA-Z0-9]+', '', 'g')) AS full_name,
             NULLIF(LOWER(TRIM(people.email)), '') AS email,
             NULLIF(REGEXP_REPLACE(COALESCE(people.phone, ''), '[^0-9]+', '', 'g'), '') AS phone,
             people.birthdate,
             NULLIF(UPPER(people.state_code), '') AS state_code,
             COALESCE(DATE_PART('year', AGE(people.birthdate))::integer, effort_ages.age) AS age
      FROM people
      LEFT JOIN effort_ages ON effort_ages.person_id = people.id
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
             COALESCE(a.email = b.email OR a.phone = b.phone OR a.birthdate = b.birthdate, FALSE) AS same_identifier,
             COALESCE(a.birthdate <> b.birthdate, FALSE) AS birthdate_conflict,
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
               WHEN birthdate_conflict OR email_conflict THEN NULL
               WHEN same_last AND same_first AND COALESCE(age_close, FALSE) THEN 1
               WHEN same_last AND (first_overlap OR first_similar) AND COALESCE(age_close, TRUE) THEN 2
               WHEN same_first_and_state AND COALESCE(age_close, FALSE) THEN 2
               WHEN same_full_name AND COALESCE(age_close, TRUE) THEN 2
             END AS tier
      FROM comparisons
    )
    SELECT a_id AS person_a_id, b_id AS person_b_id, tier
    FROM tiered
    WHERE tier IS NOT NULL
  SQL

  REMOVE_STALE_PAIRS_SQL = <<~SQL.squish.freeze
    DELETE FROM duplicate_person_pairs
    WHERE status = 0
      AND NOT EXISTS (
        SELECT 1 FROM found_duplicate_person_pairs found
        WHERE found.person_a_id = duplicate_person_pairs.person_a_id
          AND found.person_b_id = duplicate_person_pairs.person_b_id
      )
  SQL

  # Dismissed rows are left alone, so a dismissed pair stays dismissed. Returns the count of new rows.
  UPSERT_PAIRS_SQL = <<~SQL.squish.freeze
    WITH upserted AS (
      INSERT INTO duplicate_person_pairs (person_a_id, person_b_id, tier, status, created_at, updated_at)
      SELECT person_a_id, person_b_id, tier, 0, NOW(), NOW() FROM found_duplicate_person_pairs
      ON CONFLICT (person_a_id, person_b_id) DO UPDATE
        SET tier = EXCLUDED.tier, updated_at = EXCLUDED.updated_at
        WHERE duplicate_person_pairs.status = 0 AND duplicate_person_pairs.tier <> EXCLUDED.tier
      RETURNING (xmax = 0) AS inserted
    )
    SELECT COUNT(*) FROM upserted WHERE inserted
  SQL
end
