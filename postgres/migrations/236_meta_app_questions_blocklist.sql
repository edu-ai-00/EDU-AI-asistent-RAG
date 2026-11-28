-- 236: questions about the app itself get the capabilities answer; two more insults are
-- refused (2026-11-26).
--
-- The meta list (qa_blocklist category 'meta', migration 229) held questions about the
-- assistant ("how old are you", "what is your name") but not about the app it runs in.
-- In the production log users of the admissions chat ask what the app is for, who it is
-- meant for, what it can do or how to use it; with no curated entry these went through
-- the cascade like any question, at best to a generated answer. Same matching as 229: the WHOLE folded query (after the
-- meta fillers such as "vlastně", "vše", "prosím" are dropped) must equal a phrase, so
-- "Co umí tato aplikace?" matches, while a question that only mentions the app, such as
-- one about practising for the exam in it, does not.
--
-- Two insults were not in the profanity list, so a message such as "you are a <insult>"
-- fell through to the capabilities answer (meta) instead of the refusal: "blbec" and its
-- diminutive. Only the nouns are added. The adjective and adverb ("blbý", "blbě") are
-- common in ordinary questions ("the application form is filled in wrong") and must not
-- be refused. The guard matches a single word on its folded form and its lemma only
-- (route._load_blocklist reads term_norm and term_lemma; term_stem and the use_* flags
-- are kept like the existing rows but not read): the lemma of the nouns is "blbec", of
-- the adjective "blby" and of the adverb "blbe". The vocative "blbečku" has its own
-- lemma and is listed separately.
--
-- Checked before release on 8,213 messages (the regression sets, the production query log
-- Aug-Nov 2026 and a sample of conversational messages from a children's chat): no query
-- of the regression sets changes; in the production log 4 questions about the app now get
-- the capabilities answer and 2 insults the refusal; in the chat sample 5 more insults are
-- refused. Ordinary questions with the adjective or adverb are unchanged.
--
-- Rows of this migration are marked source '236'. Undo:
-- DELETE FROM edu_ai.qa_blocklist WHERE source = '236'.
--
-- Idempotent. No transaction control (runner, from 217).

DELETE FROM edu_ai.qa_blocklist WHERE source = '236';

-- meta phrases (cs): what the app is for, who it is for, what it can do, how to use it
INSERT INTO edu_ai.qa_blocklist
       (term, term_norm, term_lemma, category, severity, is_phrase, is_active, lang, source,
        term_stem, use_norm, use_lemma, use_stem)
SELECT v.term, v.term_norm, NULL, 'meta', 0, true, true, 'cs', '236',
       v.term_norm, true, false, false
  FROM (VALUES
        ('k čemu je tato aplikace',          'k cemu je tato aplikace'),
        ('k čemu je tahle aplikace',         'k cemu je tahle aplikace'),
        ('k čemu je ta aplikace',            'k cemu je ta aplikace'),
        ('k čemu je aplikace',               'k cemu je aplikace'),
        ('k čemu je tato aplikace určena',   'k cemu je tato aplikace urcena'),
        ('k čemu slouží tato aplikace',      'k cemu slouzi tato aplikace'),
        ('k čemu slouží aplikace',           'k cemu slouzi aplikace'),
        ('pro koho je tato aplikace',        'pro koho je tato aplikace'),
        ('pro koho je tahle aplikace',       'pro koho je tahle aplikace'),
        ('pro koho je aplikace',             'pro koho je aplikace'),
        ('pro koho je tato aplikace určena', 'pro koho je tato aplikace urcena'),
        ('pro koho je aplikace určena',      'pro koho je aplikace urcena'),
        ('co umí tato aplikace',             'co umi tato aplikace'),
        ('co umí tahle aplikace',            'co umi tahle aplikace'),
        ('co umí aplikace',                  'co umi aplikace'),
        ('co je tato aplikace',              'co je tato aplikace'),
        ('co je to za aplikaci',             'co je to za aplikaci'),
        ('jak zacházet s touto aplikací',    'jak zachazet s touto aplikaci'),
        ('jak používat tuto aplikaci',       'jak pouzivat tuto aplikaci'),
        ('jak se používá tato aplikace',     'jak se pouziva tato aplikace')
       ) AS v(term, term_norm)
 WHERE NOT EXISTS (SELECT 1 FROM edu_ai.qa_blocklist b
                    WHERE b.category = 'meta' AND b.is_active
                      AND b.term_norm = v.term_norm AND b.lang = 'cs');

-- insults (cs, profanity): single words, matched on the folded word and on the lemma,
-- like the existing entries of this kind (e.g. "debil"); no stem
INSERT INTO edu_ai.qa_blocklist
       (term, term_norm, term_lemma, category, severity, is_phrase, is_active, lang, source,
        term_stem, use_norm, use_lemma, use_stem)
SELECT v.term, v.term_norm, v.term_lemma, 'profanity', 1, false, true, 'cs', '236',
       v.term_stem, true, true, false
  FROM (VALUES
        ('blbec',   'blbec',   'blbec',   'blbec'),
        ('blbečku', 'blbecku', 'blbecku', 'blbeck')
       ) AS v(term, term_norm, term_lemma, term_stem)
 WHERE NOT EXISTS (SELECT 1 FROM edu_ai.qa_blocklist b
                    WHERE b.category = 'profanity' AND b.is_active
                      AND b.term_norm = v.term_norm AND b.lang = 'cs');

-- self-check: every phrase and insult of this migration is active, and no insult row
-- carries the adjective or adverb form or lemma
DO $$
DECLARE
  missing text;
BEGIN
  SELECT string_agg(p, ', ') INTO missing
    FROM unnest(ARRAY['k cemu je tato aplikace', 'k cemu je tahle aplikace',
                      'k cemu je ta aplikace', 'k cemu je aplikace',
                      'k cemu je tato aplikace urcena', 'k cemu slouzi tato aplikace',
                      'k cemu slouzi aplikace', 'pro koho je tato aplikace',
                      'pro koho je tahle aplikace', 'pro koho je aplikace',
                      'pro koho je tato aplikace urcena', 'pro koho je aplikace urcena',
                      'co umi tato aplikace', 'co umi tahle aplikace', 'co umi aplikace',
                      'co je tato aplikace', 'co je to za aplikaci',
                      'jak zachazet s touto aplikaci', 'jak pouzivat tuto aplikaci',
                      'jak se pouziva tato aplikace']) AS p
   WHERE NOT EXISTS (SELECT 1 FROM edu_ai.qa_blocklist b
                      WHERE b.category = 'meta' AND b.is_active AND b.term_norm = p);
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION '236: meta phrases missing: %', missing;
  END IF;
  SELECT string_agg(p, ', ') INTO missing
    FROM unnest(ARRAY['blbec', 'blbecku']) AS p
   WHERE NOT EXISTS (SELECT 1 FROM edu_ai.qa_blocklist b
                      WHERE b.category = 'profanity' AND b.is_active AND b.term_norm = p);
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION '236: insults missing: %', missing;
  END IF;
  IF EXISTS (SELECT 1 FROM edu_ai.qa_blocklist
              WHERE source = '236' AND category = 'profanity'
                AND (term_norm IN ('blbe', 'blby') OR term_lemma IN ('blbe', 'blby'))) THEN
    RAISE EXCEPTION '236: an insult row would also refuse the adjective or adverb';
  END IF;
END $$;
