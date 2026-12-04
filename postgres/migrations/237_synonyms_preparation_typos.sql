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
-- Idempotent: each new group is replaced, the added spellings and the stop-word
-- are deleted and inserted again. No transaction control (runner, from 217).

DELETE FROM edu_ai.qa_synonym
 WHERE group_id IN ('syn_gymnazium', 'syn_priprava')
    OR (group_id = 'syn_prijimacky' AND term IN ('prijmacky', 'přímačky', 'přímačkách', 'primacky'));

INSERT INTO edu_ai.qa_synonym
       (group_id, kind, term, term_norm, term_lemma, term_stem, is_key, lang, source, is_active)
VALUES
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
 ('syn_priprava','entity','učit',       'ucit',       'ucit',       'ucit',     false,'cs','init',true);

-- "mam" without diacritics (lemma `mamit`) out of the coverage, like "mám" (`mit`)
DELETE FROM edu_ai.qa_stopword
 WHERE scope = 'coverage' AND lang = 'cs' AND note = '237: mam bez diakritiky';

INSERT INTO edu_ai.qa_stopword (term, lang, is_active, note, scope, term_norm, term_lemma, term_stem)
VALUES ('mamit', 'cs', true, '237: mam bez diakritiky', 'coverage', 'mam', 'mamit', 'mam')
ON CONFLICT (lang, term, scope) DO NOTHING;

-- self-check: the groups and spellings are present with their term counts, none
-- of the groups touched here carries a rejected or too common token, and the
-- stop-word is there (a row an operator switched off stays off)
DO $$
DECLARE
  want CONSTANT jsonb := '{"syn_gymnazium":2,"syn_priprava":4}';
  g text;
  n int;
BEGIN
  FOR g IN SELECT jsonb_object_keys(want) LOOP
    SELECT count(*) INTO n FROM edu_ai.qa_synonym
     WHERE group_id = g AND is_active AND lang = 'cs' AND kind = 'entity';
    IF n <> (want ->> g)::int THEN
      RAISE EXCEPTION '237: group % has % terms, expected %', g, n, want ->> g;
    END IF;
  END LOOP;
  IF (SELECT count(*) FROM edu_ai.qa_synonym
       WHERE group_id = 'syn_prijimacky' AND lang = 'cs'
         AND term IN ('prijmacky', 'přímačky', 'přímačkách', 'primacky')) <> 4 THEN
    RAISE EXCEPTION '237: admission-exam misspellings missing';
  END IF;
  IF EXISTS (SELECT 1 FROM edu_ai.qa_synonym
              WHERE group_id IN ('syn_gymnazium', 'syn_priprava', 'syn_prijimacky', 'syn_priklad')
                AND (term_lemma IN ('test', 'jpz', 'vysvetlit', 'naucit', 'kviz')
                     OR term_norm IN ('test', 'jpz', 'vysvetlit', 'naucit', 'kviz')
                     OR term_lemma = 'prijimackach')) THEN
    RAISE EXCEPTION '237: a group carries a rejected or too common token (see "Rejected" above)';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM edu_ai.qa_stopword
                  WHERE scope = 'coverage' AND lang = 'cs' AND term = 'mamit') THEN
    RAISE EXCEPTION '237: coverage stop-word mamit missing';
  END IF;
END $$;
