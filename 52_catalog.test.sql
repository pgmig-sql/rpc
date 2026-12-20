SAVEPOINT catalog_test;
SELECT pgmig.assert_count(9);

CREATE FUNCTION rpc.catalog_test_args(
  a_id bigint,
  a_n double precision DEFAULT 1,
  a_text text DEFAULT 'one, two',
  a_quoted text DEFAULT 'it''s::text',
  a_empty text DEFAULT '',
  a_when timestamp with time zone DEFAULT NULL,
  a_expr text DEFAULT concat('one', 'two')
) RETURNS TABLE ("first column" double precision, ts timestamp with time zone, docs jsonb[])
LANGUAGE sql STABLE AS $$ SELECT a_n, a_when, NULL::jsonb[] $$;

SELECT rpc.method('catalog_test_args', 'rpc', 'catalog_test_args',
  a_args := '{"a_text":"comma"}', a_result := '{"ts":"instant"}');

-- OUT occupies a position in the signature but not in the input type vector.
CREATE FUNCTION rpc.catalog_test_modes(
  IN a_id integer, OUT answer text, INOUT a_name text DEFAULT 'x, y',
  IN a_tags text[] DEFAULT NULL
) LANGUAGE sql STABLE AS $$ SELECT a_id::text, a_name $$;
CREATE FUNCTION rpc.catalog_test_zero() RETURNS integer LANGUAGE sql AS $$ SELECT 1 $$;

CREATE TABLE rpc.catalog_test_row (id bigint, removed integer, note text);
ALTER TABLE rpc.catalog_test_row DROP COLUMN removed;
COMMENT ON COLUMN rpc.catalog_test_row.note IS 'description';
CREATE FUNCTION rpc.catalog_test_rows() RETURNS SETOF rpc.catalog_test_row
LANGUAGE sql STABLE AS $$ SELECT * FROM rpc.catalog_test_row $$;

SET LOCAL search_path = pg_catalog;
SELECT pgmig.assert_eq('error object without rpc on search_path',
  rpc.error_object('test', 'Hi {{ name }}', '{"name":"Pat"}')::jsonb,
  '{"code":"test","message":"Hi Pat","data":{"name":"Pat"}}'::jsonb);

SELECT pgmig.assert_eq('input types, required flags and literal defaults',
  (SELECT jsonb_agg(jsonb_build_array(arg, type, required, def_val, anno) ORDER BY ordinality)
     FROM rpc.func_args('catalog_test_args') WITH ORDINALITY WHERE arg <> 'a_expr'),
  '[
    ["a_id","bigint",true,null,null],
    ["a_n","double precision",false,"1",null],
    ["a_text","text",false,"one, two","comma"],
    ["a_quoted","text",false,"it''s::text",null],
    ["a_empty","text",false,"",null],
    ["a_when","timestamp with time zone",false,null,null]
  ]'::jsonb);

SELECT pgmig.assert_eq('expression default stays intact',
  (SELECT def_val FROM rpc.func_args('catalog_test_args') WHERE arg = 'a_expr'),
  pg_get_function_arg_default('rpc.catalog_test_args'::regproc, 7));

SELECT pgmig.assert_eq('table result names, multiword types and annotations',
  (SELECT jsonb_agg(jsonb_build_array(arg, type, anno) ORDER BY ordinality)
     FROM rpc.func_result('catalog_test_args') WITH ORDINALITY),
  '[["first column","double precision",null],
    ["ts","timestamp with time zone","instant"],
    ["docs","jsonb[]",null]]'::jsonb);

SELECT pgmig.assert_eq('INOUT counts as input, OUT does not',
  (SELECT jsonb_agg(jsonb_build_array(id, arg, type, required, def_val) ORDER BY id)
     FROM rpc.pg_func_args('rpc', 'catalog_test_modes')),
  '[[1,"a_id","integer",true,null],[3,"a_name","text",false,"x, y"],
    [4,"a_tags","text[]",false,null]]'::jsonb);

SELECT pgmig.assert_eq('OUT and INOUT result order',
  (SELECT array_agg(arg ORDER BY ordinality)
     FROM rpc.pg_func_result('rpc', 'catalog_test_modes') WITH ORDINALITY),
  ARRAY['answer','a_name']);

SELECT pgmig.assert_eq('named results skip dropped fields and keep comments',
  (SELECT jsonb_agg(jsonb_build_array(arg, type, comment) ORDER BY ordinality)
     FROM rpc.pg_func_result('rpc', 'catalog_test_rows') WITH ORDINALITY),
  '[["id","bigint",null],["note","text","description"]]'::jsonb);

SELECT pgmig.assert_eq('zero inputs',
  (SELECT count(*) FROM rpc.pg_func_args('rpc', 'catalog_test_zero')), 0::bigint);
SELECT pgmig.assert_eq('scalar has no result columns',
  (SELECT count(*) FROM rpc.pg_func_result('rpc', 'catalog_test_zero')), 0::bigint);

ROLLBACK TO catalog_test;
RELEASE SAVEPOINT catalog_test;
