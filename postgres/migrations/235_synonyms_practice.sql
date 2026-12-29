-- 235: synonym groups for asking where to practise (2026-11-22).
--
-- Students ask for practice material in their own words — "examples", "tasks",
-- "exercises", "to practise", "to train" — while the curated questions say
-- "practice tests" or "how to prepare". The words were not connected, so such
-- questions matched nothing or a random entry. Measured with tools/lab/regression
-- on labelled questions from production (a training and a held-out validation
-- part) and on the regression sets. Compared with the same content without the
-- groups, a curated question that uses these words ("where do I find examples
-- to practise?") gains one confident right answer in the held-out part (it was
-- a suggestion before) and one in set A; no set gains a wrong one. Without
-- such a question the groups change almost nothing: they connect words, they
-- do not add an answer. The document search (document_lexical) expands through
-- the same groups; that path was not measured (no documents in the reference).
--
-- Rejected after measuring, and guarded by the self-check below:
--   test   in the same group as "example": nearly every admission-exam entry
--          mentions a test, so the group pulled questions about examples onto
--          unrelated entries (a new confident wrong answer in the held-out part);
--   JPZ    added to syn_prijimacky: JPZ is in almost every admission-exam entry,
--          so it stopped discriminating and a confident right answer dropped to
--          a suggestion.
-- A synonym only helps when its words are rare in the corpus; a word present in
-- most entries of a pack makes every one of them a near match.
--
-- All groups are SINGLE-WORD on purpose, as in 217 (qa_common.expand_query).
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
      -- the thing to practise on; "cvičení" can also mean a PE exercise (at the
      -- time of writing the curated PE questions said "tělocvik", not "cvičení")
      ('syn_priklad','entity','příklad',  'priklad',  'priklad', 'priklad', true, 'cs','init',true),
      ('syn_priklad','entity','příklady', 'priklady', 'priklad', 'priklad', false,'cs','init',true),
      ('syn_priklad','entity','úloha',    'uloha',    'uloha',   'uloh',    false,'cs','init',true),
      ('syn_priklad','entity','úlohy',    'ulohy',    'uloha',   'uloh',    false,'cs','init',true),
      ('syn_priklad','entity','cvičení',  'cviceni',  'cviceni', 'cvicen',  false,'cs','init',true),

      -- practising itself: "procvičování" in a question, "cvičný" in the curated
      -- "cvičné testy"
      ('syn_procvicovani','entity','procvičování','procvicovani','procvicovani','procvicovan', true, 'cs','init',true),
      ('syn_procvicovani','entity','procvičit',   'procvicit',   'procvicit',   'procvicit',   false,'cs','init',true),
      ('syn_procvicovani','entity','procvičovat', 'procvicovat', 'procvicit',   'procvic',     false,'cs','init',true),
      ('syn_procvicovani','entity','cvičný',      'cvicny',      'cvicny',      'cvicn',       false,'cs','init',true),
      ('syn_procvicovani','entity','cvičné',      'cvicne',      'cvicny',      'cvicn',       false,'cs','init',true),
      ('syn_procvicovani','entity','trénovat',    'trenovat',    'trenovat',    'tren',        false,'cs','init',true),
      ('syn_procvicovani','entity','trénink',     'trenink',     'trenink',     'trenink',     false,'cs','init',true)
    ) AS v(group_id, kind, term, term_norm, term_lemma, term_stem, is_key, lang, source, is_active)
  LOOP
    n := n + 1;
    IF 'test' IN (seed.term_norm, seed.term_lemma, seed.term_stem)
       OR 'jpz' IN (seed.term_norm, seed.term_lemma, seed.term_stem) THEN
      RAISE EXCEPTION '235: a practice group carries test or jpz';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM edu_ai.qa_synonym q
                    WHERE q.group_id = seed.group_id AND q.lang = seed.lang
                      AND q.kind = seed.kind AND q.term = seed.term) THEN
      INSERT INTO edu_ai.qa_synonym
             (group_id, kind, term, term_norm, term_lemma, term_stem, is_key, lang, source, is_active)
      VALUES (seed.group_id, seed.kind, seed.term, seed.term_norm, seed.term_lemma,
              seed.term_stem, seed.is_key, seed.lang, seed.source, seed.is_active);
      IF NOT FOUND THEN
        RAISE EXCEPTION '235: failed to insert % in %', seed.term, seed.group_id;
      END IF;
    END IF;
  END LOOP;
  IF n <> 12 THEN
    RAISE EXCEPTION '235: incomplete synonym seed (% terms)', n;
  END IF;
END $$;
