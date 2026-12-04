# CSE420 Lab 2 — Viva Quick Study Guide (`22201643`)

A beginner-friendly, last-minute viva cheat sheet for your **Lexical Analyzer + Syntax Analyzer (Parser) + Symbol Table** compiler project.

---

## 1. The Big Picture (How Everything Connects)

```
input.c
   │
   ▼  (1) Lexer: 22201643.l -> lex.yy.c -> yylex()
   │      Breaks source text into tokens (INT, ID, LPAREN, ADDOP, ...)
   │      Attaches lexeme info via yylval (symbol_info*)
   │
   ▼  (2) Parser: 22201643.y -> y.tab.c -> yyparse()
   │      Matches tokens against C grammar rules (bottom-up LALR(1))
   │      Logs matched rules via R(...), handles scopes & declarations
   │
   ▼  (3) Symbol Table: symbol_table.h -> scope_table.h -> symbol_info.h
          Stack of hash tables (10 buckets each, separate chaining)
          Tracks variables, arrays, and functions across nested { ... } scopes
   │
   ▼
22201643_log.txt  (rule-by-rule trace + ScopeTable snapshots + Total lines)
```

### Concrete Trace of `input.c` (Lines 1–13)
1. **Program starts (`main`)**: `table->enter_scope()` creates **ScopeTable #1 (Global)**.
2. **Line 1 (`int func(int a, float b)`)**:
   - `param_list` buffers `("int","a")` and `("float","b")` in `pending_params`.
   - Mid-rule action inserts `func` (`FUNCTION`, return `int`, 2 params) into **ScopeTable #1** (bucket `(102+117+110+99) % 10 = 8`).
   - `{` triggers `scope_enter`: creates **ScopeTable #2**, inserts `a` (bucket `97 % 10 = 7`) and `b` (bucket `98 % 10 = 8`), and clears `pending_params`.
3. **Lines 2–3 (`return a+b; }`)**:
   - `a+b` reduces `variable -> factor -> factor_info -> unary_expression -> term -> simple_expression (+)` -> `expression -> statement`.
   - On `}`, `compound_statement` prints **ScopeTable #2** + **ScopeTable #1**, then calls `exit_scope()` (destroying `#2`).
4. **Line 5 (`void main () {`)**:
   - `pending_params.clear()` + `insert_function("main", "void")` puts `main` into **ScopeTable #1** (bucket `(109+97+105+110) % 10 = 1`).
   - `{` triggers `scope_enter`: creates **ScopeTable #3** (IDs increment monotonically, so `#3`, not `#2`).
5. **Lines 6–12 (inside `main`)**:
   - `int a, b, c, i;` -> `pending_decls` buffers `a, b, c, i` (`-1`), then `variable_decl` inserts all 4 into **ScopeTable #3**.
   - `int e, f[10], g[11];` -> `e` (`VARIABLE`), `f` (`ARRAY`, size `10`), `g` (`ARRAY`, size `11`) inserted into **ScopeTable #3**.
   - `c = func(a, b);` -> `argument_list` sets `arg_count = 2`; because `PRINT_ARG_MISMATCH = true`, logs `"argument 1 type mismatch..."` and `"argument 2 type mismatch..."`.
   - `float d;` -> `d` (`VARIABLE`, `float`) inserted into **ScopeTable #3** (bucket `100 % 10 = 0`).
6. **Line 13 (`}` and EOF)**:
   - Prints **ScopeTable #3** + **ScopeTable #1**, exits `#3`.
   - `start : program` prints final **ScopeTable #1**, `main()` logs `Total lines: 13`, deletes `table`, frees `allocated`, closes files.

---

## 2. Folder Structure & Build Order (What Comes After What and Why)

When you look inside `22201643-2 final submission\22201643\`, you will see **16 files**—some that **you wrote (source files)** and others that **Flex, Bison, and G++ automatically created** when building the project.

```
amar lab 2/
└── 22201643-2 final submission/        <-- Submission wrapper folder
    └── 22201643/                       <-- Your Student-ID project folder (run commands here!)
        │
        ├── [STEP 0] STARTING SOURCE FILES (in exact dependency / build order)
        │   ├── symbol_info.h           <-- 0a. Base class: 1 symbol (no project dependencies)
        │   ├── scope_table.h           <-- 0b. 1 scope's hash table (includes symbol_info.h)
        │   ├── symbol_table.h          <-- 0c. Stack of scopes (includes scope_table.h)
        │   ├── 22201643.y              <-- 0d. Parser grammar + main() (includes symbol_table.h) — compiled FIRST
        │   ├── 22201643.l              <-- 0e. Lexer rules (includes symbol_info.h + y.tab.h) — compiled AFTER .y
        │   ├── input.c                 <-- 0f. Sample C program fed to parser.exe at the end
        │   ├── script.sh               <-- 0g. Linux/WSL automated build script
        │   └── README.md               <-- 0h. This viva study guide
        │
        ├── [STEP 1] CREATED BY: win_bison -d -y --debug --verbose 22201643.y
        │   ├── y.tab.h                 <-- Token IDs (#define IF, ID, INT, ...) needed by 22201643.l
        │   ├── y.tab.c                 <-- Generated C++ parser (yyparse + your actions + main)
        │   └── y.output                <-- Grammar & conflict report (0 conflicts!)
        │
        ├── [STEP 2] CREATED BY: g++ -w -c -o y.o y.tab.c
        │   └── y.o                     <-- Compiled parser machine code (not runnable alone yet)
        │
        ├── [STEP 3] CREATED BY: win_flex 22201643.l
        │   └── lex.yy.c                <-- Generated C++ scanner (yylex)
        │
        ├── [STEP 4] CREATED BY: g++ -fpermissive -w -c -o l.o lex.yy.c
        │   └── l.o                     <-- Compiled scanner machine code (needs y.tab.h from Step 1)
        │
        ├── [STEP 5] CREATED BY: g++ y.o l.o -o parser.exe
        │   └── parser.exe              <-- Final executable (links y.o + l.o together)
        │
        └── [STEP 6] CREATED BY: .\parser.exe input.c
            └── 22201643_log.txt        <-- Final output log (rules matched + ScopeTables + Total lines)
```

### A. Why the C++ Headers Are Included in This Order (`#include` Chain)

Think of the headers like building blocks from smallest to largest:
1. **`symbol_info.h`** comes **first** — it has zero project dependencies (only C++ `<bits/stdc++.h>`). It defines what ONE variable/array/function looks like.
2. **`scope_table.h`** comes **second** — it `#include "symbol_info.h"` because a `scope_table` stores buckets of `symbol_info*` pointers.
3. **`symbol_table.h`** comes **third** — it `#include "scope_table.h"` because a `symbol_table` manages a linked stack of `scope_table*` scopes.
4. **`22201643.y`** `#include "symbol_table.h"` (which automatically brings in `scope_table.h` and `symbol_info.h`), and **`22201643.l`** `#include "symbol_info.h"` (so `yylval` can hold `symbol_info*`).

> **What breaks if reversed?** If `scope_table.h` didn't include `symbol_info.h`, `scope_table` wouldn't know what `symbol_info*` is and compilation would fail immediately.

---

### B. Why the Build Commands Run in This Exact Order (Step 1 -> Step 6)

```
22201643.y ──(1. win_bison -d -y)──▶ y.tab.h  +  y.tab.c (+ y.output)
                                        │           │
                     ┌──────────────────┘           ▼ (2. g++ -c)
                     │                             y.o
                     ▼                              │
22201643.l ──(3. win_flex)──▶ lex.yy.c ──(4. g++ -c)──▶ l.o
                                                    │
                                                    ▼ (5. g++ link)
                                                parser.exe
                                                    │
input.c ────────────────────────────────────▶ (6. .\parser.exe input.c) ──▶ 22201643_log.txt
```

1. **Step 1 (`win_bison` on `22201643.y`) MUST run BEFORE `win_flex` / compiling `lex.yy.c`**:
   - **Why:** `22201643.l` has `#include "y.tab.h"`. Bison (`-d`) is the tool that **creates** `y.tab.h` containing all the `%token` numbers (`ID`, `INT`, `ADDOP`, etc.).
   - **Without this order:** If you compile `lex.yy.c` before running `win_bison`, `g++` crashes with `y.tab.h: No such file or directory` (or uses outdated token numbers if you edited `.y`!).
2. **Step 2 (`g++ -c` on `y.tab.c` -> `y.o`)**:
   - **Why:** Compiles the parser (`yyparse()`), symbol table code, and `main()` into machine-code object file `y.o` without linking yet (`-c`).
3. **Step 3 (`win_flex` on `22201643.l` -> `lex.yy.c`)**:
   - **Why:** Converts your regex rules into C++ scanner function `yylex()` inside `lex.yy.c`. (Note: `win_flex` itself only reads `22201643.l`, so Steps 2 and 3 can swap, **but** Step 4 needs `y.tab.h` from Step 1!)
4. **Step 4 (`g++ -fpermissive -c` on `lex.yy.c` -> `l.o`)**:
   - **Why:** Compiles `yylex()` using `y.tab.h` (from Step 1) and `symbol_info.h`. Neither `y.o` nor `l.o` can run alone yet!
5. **Step 5 (`g++ y.o l.o -o parser.exe`) MUST come AFTER both `.o` files exist**:
   - **Why (Linking):** `y.o` calls `yylex()` (which lives in `l.o`), while `l.o` accesses `lines`, `outlog`, `yylval`, and `allocated` (which live in `y.o` via `extern`). The linker glues those two halves together into `parser.exe`.
   - **Without this step:** You only have raw `.o` object files—Windows cannot execute them.
6. **Step 6 (`.\parser.exe input.c` -> `22201643_log.txt`) comes LAST**:
   - **Why:** Runs the finished compiler front-end on `input.c` and writes the trace + ScopeTable snapshots into `22201643_log.txt`. (Remember: re-run Steps 1–6 whenever you edit `.y`, `.l`, or `.h`; if you ONLY edit `input.c`, you only need to re-run Step 6!)

---

## 3. Build Flags Explained

| Command / Flag | Tool | What It Does | Why We Need It |
| :--- | :--- | :--- | :--- |
| `-d` | `win_bison` / `yacc` | Generates header file (`y.tab.h`) | Shares token `#define` IDs (`ID`, `INT`, `ADDOP`, ...) with Flex (`22201643.l`) |
| `-y` | `win_bison` / `yacc` | POSIX `yacc` filename mode | Forces output names `y.tab.c` and `y.tab.h` instead of `22201643.tab.c` |
| `--debug` | `win_bison` / `yacc` | Enables Bison runtime debug code | Allows tracing parser shift/reduce steps if `yydebug = 1` |
| `--verbose` | `win_bison` / `yacc` | Generates `y.output` | Shows all grammar rules, LALR states, unused terminals, and conflicts (`0` conflicts here!) |
| `-w` | `g++` | Suppresses compiler warnings | Keeps build output clean on generated Flex/Bison C code |
| `-c` | `g++` | Compile only (no linking) | Produces object files `y.o` and `l.o` separately |
| `-o <file>` | `g++` | Names output file | Creates `y.o`, `l.o`, and final `parser.exe` (or `a.out`) |
| `-fpermissive` | `g++` | Relaxes strict C++ type rules | Needed when compiling Flex's generated `lex.yy.c` with `g++` (string literals to `char*`, etc.) |
| `%option noyywrap` | `22201643.l` | Disables `yywrap()` call at EOF | Avoids `undefined reference to yywrap` without needing `-lfl` (missing on MinGW) |

---

## 4. All Edge Cases & Quirks in This Codebase

1. **Windows `win_bison` WinGet Shim Issue (`m4sugar.m4` not found)**:
   - Calling bare `win_bison` via `WinGet\Links` fails because the `data/` folder isn't beside the shim.
   - **Fix**: Set `$env:BISON_PKGDATADIR` to the package's `data` folder (or run `win_bison.exe` from the WinGet package folder directly).
2. **`PRINT_ARG_MISMATCH = true` is a Stub/Log Toggle (Important!)**:
   - In `22201643.y` (`factor : ID LPAREN argument_list RPAREN`), it does **not** look up `func` in `table` or check real parameter types—when `PRINT_ARG_MISMATCH` is `true`, it prints `"argument i type mismatch..."` unconditionally for every argument `1..arg_count`.
   - That is why `func(a, b)` prints a mismatch for `a` too even though `a` is `int` and param 1 is `int`.
3. **Why `insert_function` Runs as a Mid-Rule Action Before `compound_statement`**:
   - Functions belong in the **outer (global) scope** (`ScopeTable #1`), NOT inside their own body scope (`ScopeTable #2`).
   - Running mid-rule also lets a recursive function see its own name while parsing its body.
4. **Why `scope_enter` is an Empty Non-Terminal Right After `{` (`LCURL`)**:
   - Bison runs a rule's main `{ ... }` action at the **end** of the rule (at `}`).
   - `scope_enter` runs immediately after `{` so `ScopeTable #2`/`#3` exists **before** parameters and local variables are parsed.
   - Nested `{ ... }` blocks inside a function also trigger `scope_enter`, where `pending_params` is already empty.
5. **Why `pending_params` and `pending_decls` Must Be Cleared Carefully**:
   - Base rules (`ID`, `type_specifier ID`, etc.) and `yyerror()` clear them so leftover items from a previous declaration or syntax error don't leak into the next rule.
   - `insert_function` intentionally does **not** clear `pending_params` because `scope_enter` still needs them right after `{`.
6. **Two Separate Memory Pools (`allocated` vs `scope_table`)**:
   - Parse-tree nodes (`R(...)` + lexer tokens) go into `allocated` and are deleted at the end of `main()`.
   - Symbol-table entries (`insert_function`, `insert_declared_variables`, `scope_enter`) are owned by `scope_table` and deleted in `~scope_table()` (or immediately in `insert_symbol()` if duplicate insertion fails).
   - Never put a symbol-table entry in `allocated`, or `delete` would run twice (double-free crash).
7. **Monotonic Scope IDs (`1`, `2`, `3`, ...)**:
   - `current_scope_id` increments in `enter_scope()` and never decrements in `exit_scope()`. That's why `main` gets **ScopeTable #3** even though **ScopeTable #2** (`func`) already exited.
8. **Shadowing vs Multiple Declaration**:
   - `table->insert()` only checks `current_scope` -> declaring `a` in `func` and `a` in `main` (or global `a` + local `a`) is allowed.
   - Declaring `int a; float a;` in the **same** scope fails `insert_in_scope()` and logs `"Error at line no: ... Multiple declaration of a"`.
   - `table->lookup()` walks from `current_scope` up through `parent_scope` pointers so inner scopes shadow outer ones.
9. **Dangling-Else Resolution**:
   - `%nonassoc LOWER_THAN_ELSE` before `%nonassoc ELSE` gives `ELSE` higher precedence, so `if (c1) if (c2) s1; else s2;` shifts `else` to the inner `if` with **0 shift/reduce conflicts**.
10. **Lexer Ordering & Line Counting Edge Cases**:
    - Keywords (`if`, `int`, `void`, ...) MUST be placed **before** `{id}` in `22201643.l` (Flex breaks equal-length ties by first rule).
    - `{newline}` uses `\r?\n` so both Windows CRLF (`\r\n`) and Linux LF (`\n`) increment `lines`.
    - Multi-line block comments `/* ... */` loop over `yytext` and increment `lines` for every `\n` inside.
11. **Unused Terminals in `y.output`**:
    - `DO`, `BREAK`, `DOUBLE`, `SWITCH`, `CASE`, `DEFAULT`, `CONTINUE` are tokenized by `22201643.l` and declared via `%token` in `22201643.y`, but have no grammar rules yet (`y.output` lists them as `Terminals unused in grammar`).
12. **Hash Function Unsigned Cast**:
    - `(unsigned char)name[i]` prevents negative char values on signed-char systems, keeping `hash % bucket_count` in `[0, 9]`.

---

## 5. `Ctrl + F` Topic Index

Search `[TOPIC:` in VS Code (`Ctrl + Shift + F` across files, or `Ctrl + F` in one file) to jump directly to any concept during your viva!

### `symbol_info.h`
- `[TOPIC: INCLUDE GUARDS]`
- `[TOPIC: STANDARD LIBRARY HEADERS]`
- `[TOPIC: SYMBOL INFO CLASS]`
- `[TOPIC: SYMBOL CORE FIELDS]`
- `[TOPIC: SYMBOL KIND & DATA TYPE]`
- `[TOPIC: ARRAY SIZE & FUNCTION ARGUMENTS]`
- `[TOPIC: FUNCTION PARAMETERS]`
- `[TOPIC: CONSTRUCTOR INITIALIZATION]`
- `[TOPIC: GETTERS & SETTERS]`
- `[TOPIC: ADDING FUNCTION PARAMETERS]`
- `[TOPIC: SYMBOL FORMATTING FOR LOGS]`
- `[TOPIC: DESTRUCTOR]`

### `scope_table.h`
- `[TOPIC: SCOPE TABLE (HASH TABLE WITH CHAINING)]`
- `[TOPIC: SCOPE TABLE DATA MEMBERS]`
- `[TOPIC: HASH FUNCTION]`
- `[TOPIC: DEFAULT & PARAMETERIZED CONSTRUCTORS]`
- `[TOPIC: LOOKUP IN SINGLE SCOPE]`
- `[TOPIC: INSERT WITH DUPLICATE CHECK]`
- `[TOPIC: DELETE FROM SCOPE]`
- `[TOPIC: PRINTING A SCOPE TABLE]`
- `[TOPIC: SCOPE TABLE MEMORY CLEANUP]`

### `symbol_table.h`
- `[TOPIC: EXTERN LOG STREAM]`
- `[TOPIC: SYMBOL TABLE (STACK OF SCOPES)]`
- `[TOPIC: SYMBOL TABLE CONSTRUCTOR]`
- `[TOPIC: SYMBOL TABLE DESTRUCTOR]`
- `[TOPIC: ENTER SCOPE (PUSH)]`
- `[TOPIC: EXIT SCOPE (POP)]`
- `[TOPIC: INSERT INTO CURRENT SCOPE]`
- `[TOPIC: REMOVE FROM CURRENT SCOPE]`
- `[TOPIC: CHAINED SCOPE LOOKUP]`
- `[TOPIC: PRINT CURRENT / ALL SCOPES]`

### `22201643.l`
- `[TOPIC: FLEX NOYYWRAP OPTION]`
- `[TOPIC: FLEX C PROLOGUE & YYSTYPE]`
- `[TOPIC: BISON TOKEN HEADER]`
- `[TOPIC: EXTERN DECLARATIONS IN LEXER]`
- `[TOPIC: ALLOCATED VECTOR FOR MEMORY CLEANUP]`
- `[TOPIC: FLEX REGEX DEFINITIONS (MACROS)]`
- `[TOPIC: CROSS-PLATFORM NEWLINE]`
- `[TOPIC: FLOAT REGEX]`
- `[TOPIC: WHITESPACE & LINE COUNTING]`
- `[TOPIC: COMMENT HANDLING (SINGLE & MULTI-LINE)]`
- `[TOPIC: KEYWORDS BEFORE IDENTIFIERS]`
- `[TOPIC: OPERATORS WITH SEMANTIC VALUES]`
- `[TOPIC: PUNCTUATION & SINGLE-PURPOSE OPERATORS]`
- `[TOPIC: IDENTIFIERS & NUMERIC LITERALS]`
- `[TOPIC: CATCH-ALL ERROR RULE]`

### `22201643.y`
- `[TOPIC: BISON C PROLOGUE & GLOBALS]`
- `[TOPIC: YYSTYPE DEFINITION]`
- `[TOPIC: LEXER-PARSER INTERFACE]`
- `[TOPIC: ARGUMENT MISMATCH LOG TOGGLE]`
- `[TOPIC: MEMORY OWNERSHIP (ALLOCATED VS SYMBOL TABLE)]`
- `[TOPIC: DEFERRED DECLARATION BUFFERS]`
- `[TOPIC: SYNTAX ERROR HANDLER (YYERROR)]`
- `[TOPIC: TEXT EXTRACTION MACRO T(x)]`
- `[TOPIC: PARSE TREE NODE BUILDER & LOGGER R(...)]`
- `[TOPIC: SAFE SYMBOL INSERTION HELPER]`
- `[TOPIC: INSERT FUNCTION INTO OUTER SCOPE]`
- `[TOPIC: INSERT DECLARED VARIABLES & ARRAYS]`
- `[TOPIC: BISON TOKEN DECLARATIONS]`
- `[TOPIC: DANGLING-ELSE PRECEDENCE]`
- `[TOPIC: START SYMBOL (ROOT OF GRAMMAR)]`
- `[TOPIC: PROGRAM & UNIT RULES (LEFT RECURSION)]`
- `[TOPIC: MID-RULE ACTION IN FUNC_DEFINITION]`
- `[TOPIC: PARAMETER LIST COLLECTION]`
- `[TOPIC: COMPOUND STATEMENT & SCOPE LIFECYCLE]`
- `[TOPIC: SCOPE_ENTER EMPTY NON-TERMINAL]`
- `[TOPIC: VARIABLE & ARRAY DECLARATIONS]`
- `[TOPIC: DECLARATION LIST & ARRAY SIZE]`
- `[TOPIC: STATEMENTS & CONTROL FLOW]`
- `[TOPIC: EXPRESSION PRECEDENCE HIERARCHY]`
- `[TOPIC: FUNCTION CALL & ARGUMENT COUNTING]`
- `[TOPIC: ARGUMENT LIST & EMPTY PRODUCTION]`
- `[TOPIC: MAIN DRIVER & CLEANUP]`

### `script.sh`
- `[TOPIC: LINUX/WSL BUILD SCRIPT]`
- `[TOPIC: BISON BUILD FLAGS]`
- `[TOPIC: COMPILE PARSER OBJECT]`
- `[TOPIC: GENERATE FLEX SCANNER]`
- `[TOPIC: COMPILE SCANNER OBJECT]`
- `[TOPIC: LINK & RUN]`

---

## 6. Top Viva Q&As

1. **Q: How do Flex and Bison communicate?**
   **A:** Bison generates `y.tab.h` with token integer IDs (`%token`) and calls `yylex()`. Flex (`22201643.l`) includes `y.tab.h`, stores extra data (like identifier name `"func"` or `"+"`) in `yylval` (`YYSTYPE = symbol_info*`), and returns the token ID. Bison reads it as `$1`, `$2`, etc.
2. **Q: Why must `#define YYSTYPE symbol_info*` appear before `#include "y.tab.h"` in `22201643.l`?**
   **A:** Otherwise `y.tab.h` defaults `YYSTYPE` to `int`, causing type-mismatch errors when Flex assigns a `symbol_info*` to `yylval`.
3. **Q: Why does `func_definition` use a mid-rule action before `compound_statement`?**
   **A:** So the function name (`func`, `main`) is inserted into the **outer/global scope** (`ScopeTable #1`) before `compound_statement` opens the function's local scope (`#2` / `#3`), which also allows recursive calls.
4. **Q: Why do we have `scope_enter` as an empty rule right after `LCURL` (`{`)?**
   **A:** Normal Bison actions run at the end of a rule (`}`). Using `scope_enter` right after `{` ensures the new `scope_table` is pushed and function parameters (`pending_params`) are inserted **before** the function body statements run.
5. **Q: Why do we need `pending_decls` for `int e, f[10], g[11];`?**
   **A:** Because Bison parses bottom-up: `declaration_list` finishes reducing `e, f[10], g[11]` before `variable_decl` combines it with `type_specifier` (`int`). So we buffer names/sizes in `pending_decls`, then insert all of them once `type_specifier` is available.
6. **Q: How does your Symbol Table handle collisions and nested scopes?**
   **A:** Each `scope_table` is a hash table of 10 buckets using separate chaining (`vector<list<symbol_info *>>`). `symbol_table` chains `scope_table` objects via `parent_scope` like a stack: `insert()` checks only `current_scope` (catching same-scope redeclarations), while `lookup()` walks from `current_scope` up to global (allowing shadowing).
7. **Q: Why is `func` in bucket 8 of ScopeTable #1?**
   **A:** ASCII sum of `"func"` = `102 + 117 + 110 + 99 = 428`; `428 % 10 = 8`.
8. **Q: What happens if you put `{id}` before `if` or `int` in `22201643.l`?**
   **A:** Flex resolves equal-length matches using the **first** rule, so `int` and `if` would match `{id}` and return `ID` instead of `INT`/`IF`, breaking the parser.
9. **Q: How is the dangling `else` problem solved?**
   **A:** `%nonassoc LOWER_THAN_ELSE` followed by `%nonassoc ELSE` gives `ELSE` higher precedence, telling Bison to shift `else` and pair it with the nearest inner `if`.
10. **Q: Why don't you get double-free crashes when cleaning up memory?**
    **A:** Parse-tree `symbol_info*` nodes go into `allocated` (freed in `main()`), while symbol-table `symbol_info*` entries are owned exclusively by `scope_table` (freed in `~scope_table()`, or immediately in `insert_symbol()` on duplicate error).

---

## 7. Copy-Paste Run Commands

### Windows PowerShell (Verified on this PC)
Open PowerShell inside the project folder (`22201643-2 final submission\22201643`) and run:

```powershell
$env:BISON_PKGDATADIR = "C:\Users\msi\AppData\Local\Microsoft\WinGet\Packages\WinFlexBison.win_flex_bison_Microsoft.Winget.Source_8wekyb3d8bbwe\data"
win_bison -d -y --debug --verbose 22201643.y
g++ -w -c -o y.o y.tab.c
win_flex 22201643.l
g++ -fpermissive -w -c -o l.o lex.yy.c
g++ y.o l.o -o parser.exe
.\parser.exe input.c
Get-Content 22201643_log.txt
```

*(Alternative without setting `$env:BISON_PKGDATADIR`: call `"C:\Users\msi\AppData\Local\Microsoft\WinGet\Packages\WinFlexBison.win_flex_bison_Microsoft.Winget.Source_8wekyb3d8bbwe\win_bison.exe"` and `"...\win_flex.exe"` directly.)*

### Linux / WSL / Git-Bash (using `script.sh`)
```bash
bash script.sh
```
