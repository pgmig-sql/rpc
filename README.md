# RPC registry

This [pgmig](https://github.com/pgmig/pgmig) package registers PostgreSQL
functions as named methods. Clients such as
[procapi](https://github.com/apisite/procapi) read the catalog through
`rpc.index`, `rpc.func_args` and `rpc.func_result`. See the
[method reference](METHODS.md) for the returned fields.

## Install and test

Start in a project directory with the pgmig CLI on your PATH. Set
`PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER` and the other connection
variables as needed. Use a disposable database to try the example.

```sh
git clone https://github.com/pgmig-sql/rpc.git sql/rpc
pgmig init pgmig
pgmig init rpc
pgmig test rpc
```

The default SQL root is `./sql`. For an existing checkout, use
`pgmig --mig.root=/path/to/packages init rpc`, where the root contains
the `rpc` directory. Repeat `init rpc` to upgrade the registry. The
default init runs the tests too. The standalone test command rolls back.

To run the catalog reader tests as an existing role, pass
`--mig.var=test_role:rpc_client` before the command when installing
the core, installing the registry and running its tests.

## Register a function

Run this example in a test database. The transaction leaves no objects behind.

```sql
BEGIN;
CREATE SCHEMA demo;
CREATE FUNCTION demo.echo(a_n double precision DEFAULT 1,
                          a_text text DEFAULT 'one, two')
RETURNS TABLE (n double precision, message text)
LANGUAGE sql STABLE AS $$ SELECT a_n, a_text $$;

SELECT rpc.method('echo', 'demo', 'echo',
                  a_args := '{"a_text":"Message to return"}');
SELECT * FROM rpc.index(ARRAY['demo']);
SELECT * FROM rpc.func_args('echo');
SELECT * FROM rpc.func_result('echo');
ROLLBACK;
```

Use named inputs and a unique function name within the schema. The
registry identifies a function by schema and name, so overloaded functions
are ambiguous. `rpc.add` is shorthand for registration under the same
name in the current schema. A consumer package can declare its dependency
with `SELECT pgmig.pkg_require('rpc');` and remove its own registrations
with `rpc.nsp_clear('consumer_schema')` in its cleanup hook.

The registry reads parameter modes, names, types and defaults from the
PostgreSQL catalog. An omitted argument and an explicit NULL can have
different meanings. Use `required` to decide whether an argument may be
omitted. A default expression is metadata and is never executed by the
registry.

For a complete consumer example see
[rpc_testing](https://github.com/pgmig-sql/rpc_testing).

## License

The MIT License (MIT), see [LICENSE](LICENSE).

Copyright (c) 2017-2020 Aleksei Kovrizhkin <lekovr+apisite@gmail.com>
