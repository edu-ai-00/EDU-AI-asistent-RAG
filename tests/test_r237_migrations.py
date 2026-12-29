"""Data regressions for R237. Run against the disposable migrate_test_env fixture.

    EDU_AI_MIGRATE_TEST_CONTAINER=b03e_pg_a python tests/test_r237_migrations.py

Each test gets its own database. Replay SQL directly to exercise the migrations
twice even though the runner normally skips registered files.
"""
import json
import unittest

from test_migrate_runner import Base, ROOT, needs_db


@needs_db
class MigrationDataTest(Base):
    def setUp(self):
        super().setUp()
        self.db = self.new_db()
        self.replay(*range(217, 229))

    def sql(self, stmt):
        return self.psql(self.db, stmt)

    def replay(self, *numbers):
        for number in numbers:
            path, = (ROOT / "postgres" / "migrations").glob(f"{number}_*.sql")
            self.sql("BEGIN;\n" + path.read_text(encoding="utf-8") + "\nCOMMIT;")

    def test_missing_null_and_explicit_parameters(self):
        steps = [
            {"step": "route", "enabled": True},
            {"step": "qa_exact", "params": None},
            {"step": "qa_vector", "params": {"cosine_min": 0.88}},
            {"step": "qa_lexical", "params": {"offer_exclude_categories": []}},
            {"step": "answer"},
        ]
        self.sql(f"""
            UPDATE edu_ai.settings SET config = '{{"pipeline":{json.dumps(steps)}}}'
             WHERE is_active AND legal_entity_code IS NULL;
            UPDATE edu_ai.settings SET config =
              '{{"pipeline":[{{"step":"route","params":{{"blocklist_before_meta":false,
                  "offer_exclude_categories":["CUSTOM"],"phrase_slack":1}}}}]}}'
             WHERE is_active AND legal_entity_code IS NOT NULL;
            INSERT INTO edu_ai.settings (label, config, is_active)
            VALUES ('r237-inactive', '{{"pipeline":[{{"step":"route"}}]}}', false);
        """)
        before = self.sql("SELECT jsonb_agg(config ORDER BY setting_id) FROM edu_ai.settings "
                          "WHERE NOT is_active OR legal_entity_code IS NOT NULL")
        default = {"offer_exclude_categories": ["CONVERSATION"]}
        steps[0]["params"] = {**default, "blocklist_before_meta": True}
        steps[1]["params"] = default
        steps[2]["params"].update(default)
        for _ in range(2):
            self.replay(231, 232)
            actual = self.sql("SELECT config->'pipeline' FROM edu_ai.settings "
                              "WHERE is_active AND legal_entity_code IS NULL")
            self.assertEqual(steps, json.loads(actual))
            self.assertEqual(before, self.sql(
                "SELECT jsonb_agg(config ORDER BY setting_id) FROM edu_ai.settings "
                "WHERE NOT is_active OR legal_entity_code IS NOT NULL"))

    def test_route_without_params_even_if_231_already_ran(self):
        self.replay(231)
        self.sql("""UPDATE edu_ai.settings SET config = '{"pipeline":[{"step":"route","params":null}]}'
                     WHERE is_active AND legal_entity_code IS NULL""")
        self.replay(232)
        self.assertEqual("true", self.sql(
            "SELECT config#>>'{pipeline,0,params,blocklist_before_meta}' "
            "FROM edu_ai.settings WHERE is_active AND legal_entity_code IS NULL"))

    def test_malformed_params_cannot_pass_silently(self):
        self.sql("""UPDATE edu_ai.settings SET config = '{"pipeline":[{"step":"route","params":42}]}'
                     WHERE is_active AND legal_entity_code IS NULL""")
        for number in (231, 232):
            with self.subTest(number=number), self.assertRaisesRegex(AssertionError, f"{number}:"):
                self.replay(number)

    def test_preserve_local_synonyms_and_disabled_spellings(self):
        self.sql("""
            INSERT INTO edu_ai.qa_synonym
                   (group_id, kind, term, term_norm, term_lemma, lang, source, is_active, setting_id)
            SELECT g, 'entity', t, token, token, lang, 'r237-local', active, s.setting_id
              FROM edu_ai.settings s CROSS JOIN (VALUES
                ('syn_priklad','test','test','cs',true),
                ('syn_procvicovani','practice','practice','en',true),
                ('syn_gymnazium','gympl','local','cs',false),
                ('syn_priprava','kvíz','kviz','cs',true),
                ('syn_prijimacky','primacky','custom','cs',true)
              ) v(g,t,token,lang,active)
             WHERE s.is_active AND s.legal_entity_code IS NULL
        """)
        local = "SELECT jsonb_agg(q ORDER BY id) FROM edu_ai.qa_synonym q WHERE source='r237-local'"
        original = self.sql(local)
        self.assertEqual(5, len(json.loads(original)))
        count = "SELECT count(*) FROM edu_ai.qa_synonym"
        before = int(self.sql(count))
        for _ in range(2):
            self.replay(235, 237)
            self.assertEqual(original, self.sql(local))
            # 12 practice + 10 preparation terms, two already curated locally.
            self.assertEqual(before + 20, int(self.sql(count)))
            self.assertEqual("0", self.sql("""
                SELECT count(*) FROM edu_ai.qa_synonym WHERE lang='cs' AND is_active
                  AND group_id='syn_gymnazium' AND term='gympl'
            """))


if __name__ == "__main__":
    unittest.main()
