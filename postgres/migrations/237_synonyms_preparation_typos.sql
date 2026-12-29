-- 237: synonym groups for exam preparation and grammar-school slang, misspellings
-- of the admission-exam word, and "mam" typed without diacritics out of the
-- coverage (2026-12-01).
--
-- Students write about the exam in their own words and often without diacritics,
-- while the curated questions use the standard forms:
--   preparation   "how should I study", "I am preparing" vs the curated "how to
--                 prepare for the exam" - the verbs were not connected;
--   grammar school the colloquial short form is in no curated question;
--   misspellings  common misspellings of the admission-exam word (a missing or
--                 swapped letter) reduce to tokens of their own, so the word did
--                 not count at all;
--   "mam"         typed without diacritics, "mám" (I have) is lemmatized to a
--                 token of its own instead of the lemma of "mít", which is already
--                 a coverage stop-word (migration 60); the leftover token only
--                 lowered the coverage of an otherwise matching question.
--
-- Measured with tools/lab/regression, compared with the same content without this
-- migration. Validation set (the labelled production questions of the
-- admission-exam chat plus the verified questions of that pack, 278 cases):
-- confident right answers 144 -> 146, right answer among the suggestions 41 -> 43,
-- confident wrong answers 4 -> 4. Test set, used once after the choice was made
-- (questions logged later and never looked at while choosing, 131 cases):
-- confident right answers 36 -> 39, confident wrong answers 5 -> 5.
--
-- Rejected after measuring, and guarded by the self-check below:
--   explain = teach   pulled a request to be taught onto the entry about what the
--                     exam invigilator may explain (a new confident wrong answer);
--   quiz in syn_priklad  pulled a request for a quiz onto an unrelated entry (a new
--                     confident wrong answer);
--   inflected forms of the admission-exam word without diacritics: no gain - a
--                     form that a few curated questions share stopped telling
--                     them apart once joined with the word every entry contains.
-- Side effect outside the measured chat: the preparation verbs also occur in the
-- school-operations pack, where two admission questions asked in that chat get a
-- school entry instead of the pointer to the admission chat.
--
-- All groups are SINGLE-WORD on purpose, as in 217 and 235 (qa_common.expand_query).
-- Reduced forms computed with eduai_normalize 3.4.1 build_forms and the active
-- normalization config, the same code as the QA ingest and the query side.
--
-- Add missing terms only. Keep local spellings, disabled entries and their IDs.
-- Check the seed itself: extra vocabulary in a school is outside this migration.
DO $$
DECLARE
  seed record;
  n int := 0;
BEGIN
  FOR seed IN
    SELECT * FROM (VALUES
      -- misspellings of the admission-exam word (the group itself is in the baseline seed)
      ('syn_prijimacky','entity','prijmacky',  'prijmacky',  'prijmacky',  'prijmack', false,'cs','init',true),
      ('syn_prijimacky','entity','přímačky',   'primacky',   'primacky',   'primack',  false,'cs','init',true),
      ('syn_prijimacky','entity','přímačkách', 'primackach', 'primackach', 'primack',  false,'cs','init',true),
      ('syn_prijimacky','entity','primacky',   'primacky',   'primacky',   'primack',  false,'cs','init',true),

      -- grammar school and its colloquial short form
      ('syn_gymnazium','entity','gymnázium','gymnazium','gymnazium','gymnazium',true, 'cs','init',true),
      ('syn_gymnazium','entity','gympl',    'gympl',    'gympl',    'gympl',    false,'cs','init',true),

      -- preparing for the exam; "učit" as in "how should I study"
      ('syn_priprava','entity','příprava',   'priprava',   'priprava',   'priprav',  true, 'cs','init',true),
      ('syn_priprava','entity','připravit',  'pripravit',  'pripravit',  'pripravit',false,'cs','init',true),
      ('syn_priprava','entity','připravovat','pripravovat','pripravovat','priprav',  false,'cs','init',true),
      ('syn_priprava','entity','učit',       'ucit',       'ucit',       'ucit',     false,'cs','init',true)
    ) AS v(group_id, kind, term, term_norm, term_lemma, term_stem, is_key, lang, source, is_active)
  LOOP
    n := n + 1;
    IF seed.term_lemma IN ('test', 'jpz', 'vysvetlit', 'naucit', 'kviz', 'prijimackach')
       OR seed.term_norm IN ('test', 'jpz', 'vysvetlit', 'naucit', 'kviz') THEN
      RAISE EXCEPTION '237: a synonym carries a rejected or too common token';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM edu_ai.qa_synonym q
                    WHERE q.group_id = seed.group_id AND q.lang = seed.lang
                      AND q.kind = seed.kind AND q.term = seed.term) THEN
      INSERT INTO edu_ai.qa_synonym
             (group_id, kind, term, term_norm, term_lemma, term_stem, is_key, lang, source, is_active)
      VALUES (seed.group_id, seed.kind, seed.term, seed.term_norm, seed.term_lemma,
              seed.term_stem, seed.is_key, seed.lang, seed.source, seed.is_active);
      IF NOT FOUND THEN
        RAISE EXCEPTION '237: failed to insert % in %', seed.term, seed.group_id;
      END IF;
    END IF;
  END LOOP;
  IF n <> 10 THEN
    RAISE EXCEPTION '237: incomplete synonym seed (% terms)', n;
  END IF;
END $$;

-- "mam" without diacritics (lemma `mamit`) out of the coverage, like "mám" (`mit`)
DELETE FROM edu_ai.qa_stopword
 WHERE scope = 'coverage' AND lang = 'cs' AND note = '237: mam bez diakritiky';

INSERT INTO edu_ai.qa_stopword (term, lang, is_active, note, scope, term_norm, term_lemma, term_stem)
VALUES ('mamit', 'cs', true, '237: mam bez diakritiky', 'coverage', 'mam', 'mamit', 'mam')
ON CONFLICT (lang, term, scope) DO NOTHING;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM edu_ai.qa_stopword
                  WHERE scope = 'coverage' AND lang = 'cs' AND term = 'mamit') THEN
    RAISE EXCEPTION '237: coverage stop-word mamit missing';
  END IF;
END $$;
