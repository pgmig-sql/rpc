-- PostgreSQL stores input types in a zero-based vector. Names and modes
-- use one-based positions in the full signature, including output columns.
CREATE OR REPLACE FUNCTION pg_func_args(a_nspname TEXT, a_proname TEXT)
  RETURNS TABLE(arg TEXT, type TEXT, id INT, required BOOL, def_val TEXT)
  STABLE LANGUAGE plpgsql AS
$_$
DECLARE
  fn pg_catalog.pg_proc%ROWTYPE;
  pos integer;
  input_no integer := 0;
  prefix text := rpc.pg_func_arg_prefix();
  literal text[];
BEGIN
  SELECT p.* INTO STRICT fn
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = a_nspname AND p.proname = a_proname;

  FOR pos IN 1 .. coalesce(cardinality(fn.proallargtypes), fn.pronargs) LOOP
    CONTINUE WHEN fn.proargmodes[pos] IN ('o', 't');
    input_no := input_no + 1;
    arg := fn.proargnames[pos];
    IF starts_with(arg, prefix) THEN
      arg := substr(arg, length(prefix) + 1);
    END IF;
    IF coalesce(arg, '') = '' THEN
      RAISE EXCEPTION 'Missing argument name for %.% at position %', a_nspname, a_proname, pos;
    END IF;

    id := pos;
    type := rpc.pg_type_name(fn.proargtypes[input_no - 1]);
    required := input_no <= fn.pronargs - fn.pronargdefaults;
    def_val := pg_catalog.pg_get_function_arg_default(fn.oid, pos);

    -- Expose simple literals as text. Leave expressions unevaluated.
    IF def_val ~ '^NULL(::.*)?$' THEN
      def_val := NULL;
    ELSIF def_val IS NOT NULL THEN
      literal := regexp_match(def_val, $re$^'((?:''|[^'])*)'(?:::[\w. "\[\]]+)?$$re$);
      IF literal IS NOT NULL THEN
        def_val := replace(literal[1], '''''', '''');
      END IF;
    END IF;
    RETURN NEXT;
  END LOOP;
END;
$_$;
SELECT pgmig.comment('f', 'pg_func_args', 'Function arguments definition');

CREATE OR REPLACE FUNCTION pg_func_result(a_nspname TEXT, a_proname TEXT)
  RETURNS TABLE(arg TEXT, type TEXT, comment TEXT)
  STABLE LANGUAGE plpgsql AS
$_$
DECLARE
  fn pg_catalog.pg_proc%ROWTYPE;
BEGIN
  SELECT p.* INTO STRICT fn
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = a_nspname AND p.proname = a_proname;

  IF fn.prorettype = 'record'::regtype THEN
    RETURN QUERY
      SELECT fn.proargnames[i], rpc.pg_type_name(fn.proallargtypes[i]), NULL::text
        FROM generate_subscripts(fn.proallargtypes, 1) AS i
       WHERE fn.proargmodes[i] IN ('o', 'b', 't')
       ORDER BY i;
  ELSE
    -- Named composite results include column comments and may have dropped fields.
    RETURN QUERY
      SELECT a.attname::text,
             CASE WHEN t.typtype = 'e' THEN 'text'
                  ELSE rpc.pg_type_name(CASE WHEN t.typtype = 'd' THEN t.typbasetype ELSE t.oid END)
             END,
             col_description(a.attrelid, a.attnum)
        FROM pg_catalog.pg_type result
        JOIN pg_catalog.pg_attribute a ON a.attrelid = result.typrelid
        JOIN pg_catalog.pg_type t ON t.oid = a.atttypid
       WHERE result.oid = fn.prorettype AND result.typtype = 'c'
         AND a.attnum > 0 AND NOT a.attisdropped
       ORDER BY a.attnum;
  END IF;
END;
$_$;
SELECT pgmig.comment('f', 'pg_func_result', 'Function result of complex type columns definition');
