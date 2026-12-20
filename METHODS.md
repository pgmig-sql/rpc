# Методы каталога RPC

Реестр хранит публичное имя метода и ссылку на функцию по схеме и имени.
В примерах используются встроенные методы пакета. Регистрация прикладной
функции показана в [README](README.md#register-a-function).

## index

`rpc.index(a_nsp text[] DEFAULT NULL)` возвращает по одной строке на каждый
метод в выбранных схемах. Пустой массив или NULL снимает фильтр. Строки
отсортированы по `code`.

```sql
SELECT * FROM rpc.index(ARRAY['rpc']);
```

| Поле | Тип | Значение |
| --- | --- | --- |
| `code` | text | Публичное имя метода |
| `nspname` | name | Схема функции |
| `proname` | name | Имя функции в PostgreSQL |
| `is_set` | boolean | Функция возвращает множество строк |
| `is_ro` | boolean | Функция объявлена STABLE или IMMUTABLE |
| `is_struct` | boolean | Результат имеет составной тип или тип record |
| `result` | text | Имя типа результата, NULL для record |
| `anno` | text | Описание функции |
| `sample` | text | Пример аргументов в формате JSON |

## func_args

`rpc.func_args(a_code text)` принимает публичное имя метода и возвращает
входные параметры в порядке объявления. INOUT входит и в аргументы, и в
результат. OUT и поля RETURNS TABLE во входной список не попадают.

```sql
SELECT * FROM rpc.func_args('func_args');
```

| Поле | Тип | Значение |
| --- | --- | --- |
| `arg` | text | Имя параметра после удаления префикса из `rpc.pg_func_arg_prefix()` |
| `type` | text | Полный тип, например `double precision` или `text[]` |
| `required` | boolean | Параметр объявлен без DEFAULT |
| `def_val` | text | Значение строкового литерала или текст выражения по умолчанию |
| `anno` | text | Описание аргумента |

Значение `def_val` равно SQL NULL и для обязательного параметра, и для
`DEFAULT NULL`. Их различает поле `required`. У `DEFAULT 'one, two'`
значение равно `one, two`. Выражения возвращаются без вычисления.

## func_result

`rpc.func_result(a_code text)` возвращает поля составного результата в
порядке объявления. Для скалярного результата список пуст.

```sql
SELECT * FROM rpc.func_result('func_args');
```

| Поле | Тип | Значение |
| --- | --- | --- |
| `arg` | text | Имя поля результата |
| `type` | text | Тип поля |
| `anno` | text | Описание из реестра или комментарий столбца |

## Вызов через apisite

По умолчанию `procapi` убирает префикс `a_` у входных параметров.
При `--api.arg_prefix=` передавайте полные имена `a_code` и `a_nsp`.

```sh
H=http://localhost:8080/rpc
curl -fsS "$H/func_args?code=func_args"
curl -fsS "$H/func_result?code=func_args"
curl -fsS -H 'Content-Type: application/json' -d '{"nsp":["rpc"]}' "$H/index"
```
