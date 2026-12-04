# CSE420 Compiler Project — Quick Viva Study Guide (`22201643`)

A compact, high-yield guide to understand the entire codebase, run it on Windows or Linux, and answer viva questions in seconds.

---

## 1. The 30-Second Big Picture

This project is the **front-end of a C-like compiler** combining **Phase 1 (Lexical Analysis)** and **Phase 2 (Syntax Analysis)**:

```text
input.txt (C-like source code)
   │
   ▼
22201643.l  ──(flex)──▶ lex.yy.c   [Lexer: groups characters into TOKENS + lexemes]
   │  passes token ID + symbol_info* (via yylval)
   ▼
22201643.y  ──(bison)─▶ y.tab.c    [Parser: checks grammar rules, logs reductions]
   │  generates y.tab.h (shared token IDs)
   ▼
22201643_log.txt                   [Output log: tokens, matched rules, errors, total lines]
```

* **`symbol_info.h`**: A tiny C++ class acting as a **parcel box** carrying `(symbol_name, symbol_type)` from the lexer to the parser and up the parse tree.
* **`22201643.l` (Flex)**: Scans raw text using regex, skips whitespace/comments, counts lines (`line_num++`), logs tokens, and returns token IDs to the parser.
* **`22201643.y` (Yacc/Bison)**: Calls `yylex()` repeatedly inside `yyparse()`, matches tokens against C grammar rules bottom-up (`LALR(1)`), and writes matched rules to `22201643_log.txt`.

---

## 2. How to Run This Code

### On Windows (PowerShell — using WinFlexBison + MinGW `g++`)
Open a terminal in the `22201643` folder and run:

```powershell
win_bison -d -y --debug --verbose 22201643.y
g++ -w -c -o y.o y.tab.c
win_flex 22201643.l
g++ -fpermissive -w -c -o l.o lex.yy.c
g++ y.o l.o -o a.exe
.\a.exe input.txt
```

### On Linux / WSL (`script.sh`)
```bash
bash script.sh
```
*(Runs `yacc -d -y --debug --verbose 22201643.y`, `flex 22201643.l`, compiles with `g++`, and runs `./a.out input.txt`.)*

### Output
* Produces **`22201643_log.txt`** containing every token found, every grammar rule reduced, any lexical/syntax errors, and `Total lines: <n>`.

### What Every Build Flag Does
| Flag | Meaning & Why It's Used |
| :--- | :--- |
| `-d` | Generates **`y.tab.h`** with all `%token` integer IDs so `22201643.l` can `#include "y.tab.h"`. |
| `-y` | Yacc compatibility mode (outputs `y.tab.c` and `y.tab.h` instead of `22201643.tab.c`). |
| `--debug` | Enables Bison runtime debugging hooks. |
| `--verbose` | Creates **`y.output`** showing all LALR(1) states and any shift/reduce conflicts. |
| `-w` | Suppresses compiler warnings. |
| `-c` | Compile only to object file (`.o`) without linking yet. |
| `-fpermissive` | Allows older C-style conversions inside Flex-generated `lex.yy.c` when compiled with `g++`. |
| `-o <file>` | Sets the output file name (`y.o`, `l.o`, `a.exe` / `a.out`). |

---

## 3. Codebase Breakdown (With WHY & WITHOUT IT)

### A. `symbol_info.h`
* **What it stores**:
  * `symbol_name`: lexeme (e.g. `"sum"`) or reconstructed code (e.g. `"sum=0;"`).
  * `symbol_type`: category label (e.g. `"ID"`, `"CONST_INT"`, `"expr_stmt"`).
* **Methods**: Constructor `symbol_info(n, t)`, `getnameofsymbol()`, `gettypeofsymbol()`.
* **WHY**: By default, Yacc/Bison only passes a single `int` token ID.
* **WITHOUT IT**: We could not pass variable names or numbers like `"sum"` or `"3.14159E-10"` from `.l` to `.y`.

---

### B. `22201643.l` (Lexical Analyzer)

1. **`%option noyywrap`**
   * **WHY**: Tells Flex to stop cleanly at EOF.
   * **WITHOUT IT**: Linker fails looking for `yywrap()` unless you link `-lfl`.
2. **`#define YYSTYPE symbol_info*` + `#include "y.tab.h"` + `extern YYSTYPE yylval;`**
   * **WHY**: `YYSTYPE` sets the data type of `yylval` (and `$1`, `$$` in `.y`). `y.tab.h` imports token numbers (`IF`, `ID`, etc.).
   * **WITHOUT IT**: `yylval` defaults to `int` (type error), and token names like `IF`/`ID` are undeclared.
3. **`RET(T)` macro (`do { ... } while(0)`)**
   * Creates `new symbol_info((string)yytext, #T)` (`#T` turns `ID` into `"ID"`), assigns `yylval`, logs `"Line no ... Token <T> Lexeme ... found"`, and returns `T`.
   * **WHY `do { ... } while(0)`**: Makes the multi-line macro behave as one safe statement (won't break inside an `if` without `{}`).
4. **Regular Definitions**
   * `delim`: `[ \t\v\r\f]` → `ws`: `{delim}+` (ignored)
   * `newline`: `\n` (increments `line_num++`)
   * `id`: `{letter_}({letter_}|{digit})*` (e.g. `sum`, `_x`, `var1`, NOT `1var`)
   * `exp`: `[Ee][+-]?{digit}+` (e.g. `E-10`, `e+5`)
   * `integer`: `{digit}+` (e.g. `0`, `10`)
   * `float`: `({digit}*\.{digit}+({exp})?)|({digit}+\.({exp})?)|({digit}+{exp})`
     * Covers `.5`, `3.14159E-10`, `5.`, `2e5`.
5. **Comments**
   * `"//".*` ignores single-line comments.
   * `"/*"([^*]|\*+[^*/])*\*+"/"` ignores multi-line comments and runs a `for` loop over `yytext` to count `\n` so `line_num` stays accurate.
6. **Keywords BEFORE `{id}`**
   * **WHY**: `"if"` matches both `if` and `{id}`. On equal-length ties, Flex picks the **first** rule.
   * **WITHOUT IT**: `if` would become `ID` instead of `IF`.
7. **Longest Match (Maximal Munch)**
   * **WHY**: Flex always picks the pattern matching the **most characters**.
   * **Examples**: `i++` matches `INCOP` (`++`, 2 chars) instead of two `ADDOP` (`+`). `3.14159E-10` matches `CONST_FLOAT` (11 chars) instead of `CONST_INT` (`3`, 1 char).
8. **Catch-all `.`**
   * Any unrecognized character (like `@` or `$`) logs `"Error at line no ... Unrecognized character ..."`.

---

### C. `22201643.y` (Syntax Analyzer / Parser)

1. **`T(x)` and `R(rule, text, type)`**
   * `T(x)` expands to `((x)->getnameofsymbol())`.
   * `R(...)` logs `"At line no: <line_num> <rule>"` and the matched code `text` to `outlog`, then returns `new symbol_info(text, type)` for `$$`.
2. **Dangling Else Fix (`%nonassoc LOWER_THAN_ELSE` / `%nonassoc ELSE`)**
   * **Problem**: In `if (a) if (b) s1; else s2;`, when the parser sees `ELSE`, it has a **shift/reduce conflict** (attach `else` to outer `if` by reducing, or inner `if` by shifting?).
   * **Solution**: `ELSE` is declared *after* `LOWER_THAN_ELSE` (giving `ELSE` higher precedence). The `if`-without-`else` rule gets `%prec LOWER_THAN_ELSE`. So Bison **shifts `ELSE`**, binding `else` to the **nearest inner `if`**.
   * **WITHOUT IT**: Bison warns about a shift/reduce conflict.
3. **Left Recursion (`program : program unit`, `statements : statements statement`, `simple_expression : simple_expression ADDOP term`)**
   * **WHY**: Bottom-up `LALR(1)` parsers keep stack usage constant with left recursion (reducing immediately as items arrive), whereas right recursion (`unit program`) pushes everything onto the stack first.
4. **Operator Precedence via Grammar Hierarchy**
   Built from **lowest** precedence (top) to **highest** precedence (bottom):
   1. `expression` (`=`) — lowest
   2. `logic_expression` (`&&`, `||`)
   3. `rel_expression` (`<`, `>`, `==`, `<=`, `>=`, `!=`)
   4. `simple_expression` (`+`, `-`)
   5. `term` (`*`, `/`, `%`)
   6. `unary_expression` (unary `+`, `-`, `!`)
   7. `factor_info` → `factor` (`variable`, `ID(args)`, `(expr)`, `CONST_INT`, `CONST_FLOAT`, `var++`, `var--`) — highest
   * **WHY**: Higher-precedence operations sit deeper in the grammar, so `i % 2` (`term`) reduces *before* `== 0` (`rel_expression`).
5. **`main(int c, char *v[])`**
   * Checks `c != 2` (expects 1 input filename argument).
   * Opens `v[1]` into `yyin` (Flex's input file pointer) and `"22201643_log.txt"` into `outlog`.
   * Sets `line_num = 1`, calls `yyparse()`, prints `Total lines: <line_num>`, and closes both files.

---

## 4. End-to-End Trace Example (`input.txt` Line 14)

Input line:
```c
f = 3.14159E-10 + .5;
```

1. **Lexer (`22201643.l`)** emits:
   `ID("f")` → `ASSIGNOP("=")` → `CONST_FLOAT("3.14159E-10")` → `ADDOP("+")` → `CONST_FLOAT(".5")` → `SEMICOLON(";")`
2. **Parser (`22201643.y`)** reduces bottom-up:
   * `ID("f")` → `variable : ID`
   * `CONST_FLOAT("3.14159E-10")` → `factor` → `factor_info` → `unary_expression` → `term` → `simple_expression`
   * `CONST_FLOAT(".5")` → `factor` → `factor_info` → `unary_expression` → `term`
   * `simple_expression ADDOP term` → `simple_expression` (`"3.14159E-10+.5"`)
   * `simple_expression` → `rel_expression` → `logic_expression`
   * `variable ASSIGNOP logic_expression` → `expression` (`"f=3.14159E-10+.5"`)
   * `expression SEMICOLON` → `expression_statement` → `statement` → `statements`

*(Bonus observation: in `22201643_log.txt`, the lookahead token like `+` or `;` is logged **before** the preceding expression reduces, because Bison uses **1-token lookahead (`LALR(1)`)** to decide when to shift vs reduce.)*

---

## 5. `Ctrl + F` Topic Index (Search Inside Code Files)

You can press **`Ctrl + F`** in `symbol_info.h`, `22201643.l`, or `22201643.y` and search these exact `[TOPIC: ...]` tags:

| Search Term | File | What It Explains |
| :--- | :--- | :--- |
| `symbol_info` | `symbol_info.h` | Parcel box class & token vs lexeme |
| `noyywrap` | `22201643.l` | Why `%option noyywrap` is needed |
| `YYSTYPE` / `yylval` | `22201643.l` | Passing `symbol_info*` from lexer to parser |
| `y.tab.h` | `22201643.l` | Shared token definitions via `-d` flag |
| `RET macro` | `22201643.l` | `yytext`, `#T` stringizing, `do { ... } while(0)` |
| `regex` | `22201643.l` | `id`, `integer`, `float`, `exp` regular definitions |
| `keyword vs id` | `22201643.l` | Why keywords must come before `{id}` |
| `longest match` | `22201643.l` | Why `++` beats `+` and floats beat integers |
| `yyerror` | `22201643.y` | How syntax errors are reported |
| `dangling else` | `22201643.y` | `%nonassoc` + `%prec LOWER_THAN_ELSE` |
| `left recursion` | `22201643.y` | Why `program : program unit` saves LALR stack |
| `operator precedence` | `22201643.y` | How the layered grammar enforces precedence |
| `main` | `22201643.y` | `yyin`, `yyparse()`, command-line args, log closing |

---

## 6. Top 10 Rapid-Fire Viva Q&A

1. **Token vs Lexeme?** Lexeme = actual text (`sum`); Token = category (`ID`).
2. **What is `symbol_info`?** A class used as `YYSTYPE` to pass `(symbol_name, symbol_type)` via `yylval`, `$1`, and `$$`.
3. **Why `#define YYSTYPE symbol_info*`?** Default `YYSTYPE` is `int`, which cannot hold strings/objects.
4. **Why keywords before `{id}`?** Tie-breaking in Flex picks the first matching rule.
5. **Why doesn't `++` split into `+` `+`?** Longest Match (Maximal Munch) rule.
6. **What is `%option noyywrap`?** Stops Flex at EOF automatically without needing `-lfl`.
7. **How is Dangling Else solved?** `%nonassoc LOWER_THAN_ELSE` before `%nonassoc ELSE` + `%prec LOWER_THAN_ELSE` so `else` shifts to the nearest `if`.
8. **How is precedence handled without `%left`?** Layered grammar (`expression` at top = lowest, `factor` at bottom = highest).
9. **Why left recursion in `program : program unit`?** Keeps LALR(1) parser stack size constant.
10. **What do `-d` and `--verbose` do?** `-d` generates `y.tab.h`; `--verbose` generates `y.output` (parser states & conflicts).

---

## 7. Tricky Viva Edge Cases (100% Coverage)

1. **`$$`, `$1`, `$2`... & `extern` Sharing**:
   * In a grammar action, `$1`, `$2`, ... refer left-to-right (1-indexed) to the `symbol_info*` values of the RHS items, and `$$` is the value returned for the LHS non-terminal.
   * `line_num` and `outlog` are **defined** in `22201643.y` and declared **`extern`** in `22201643.l` so both files share the exact same line counter and log file.
2. **Why `printf("hello");` Gives a Syntax Error**:
   * In `22201643.l`, `printf` returns token `PRINTLN`.
   * In `22201643.y`, the rule is `PRINTLN LPAREN ID RPAREN SEMICOLON`, which only accepts a single variable `ID` (like `printf(sum);`), not string literals.
3. **Tokens Declared in `.l` / `%token` Without Grammar Rules**:
   * `DO`, `BREAK`, `DOUBLE`, `SWITCH`, `CASE`, `DEFAULT`, `CONTINUE`, `GOTO`, and `COLON` are tokenized by Flex and listed in `%token`, so using them won't cause a *lexical* error—but because no grammar production uses them yet, they trigger a *syntax* error in `yyparse()`.
4. **Why `a + b + c` Works, While `a && b && c` or `a < b < c` (Without `()`) Fails**:
   * `simple_expression` (`+`, `-`) and `term` (`*`, `/`, `%`) are **left-recursive**, allowing chaining (`a + b + c`).
   * `logic_expression` (`rel_expression LOGICOP rel_expression`) and `rel_expression` (`simple_expression RELOP simple_expression`) are **non-associative** (not recursive), so chaining requires parentheses.
5. **Why `for(...)` Has No Extra `;` & What `factor_info` Is**:
   * In `FOR LPAREN expression_statement expression_statement expression RPAREN statement`, `T($3)+T($4)+T($5)` needs no extra `;` because `expression_statement` already includes its trailing `;` (e.g., `i=0;` and `i<10;`).
   * `factor_info : factor` is an extra intermediate pass-through non-terminal between `unary_expression` and `factor`.
6. **Optional Parts**:
   * `param_list` supports both named (`int a, int b`) and unnamed (`int, float`) parameters.
   * `argument_list` has an empty `|` production so zero-argument calls like `main()` or `foo()` work.
7. **What `input.txt` Tests**:
   * Global scalar & 1D array declarations (`int x, y[10]; float z;`), function with parameters (`add`), `main()`, scientific float + leading-dot float (`3.14159E-10 + .5`), `for` loop, `if-else`, `while` with `&&` and `!=`, `++`, `--`, `!`, array indexing (`y[2]`), `printf(sum);`, and `return 0;`.

---

## 8. Copy-Paste Commands to Run the File

### Windows (PowerShell)
```powershell
cd "c:\Users\msi\Desktop\cse420labs\22201643 (1)\22201643"
win_bison -d -y --debug --verbose 22201643.y
g++ -w -c -o y.o y.tab.c
win_flex 22201643.l
g++ -fpermissive -w -c -o l.o lex.yy.c
g++ y.o l.o -o a.exe
.\a.exe input.txt
```
*(Output is written to `22201643_log.txt`.)*

### Linux / WSL
```bash
bash script.sh
```

### Clean Up Generated Files (Optional)
```powershell
Remove-Item -Force -ErrorAction SilentlyContinue y.tab.c, y.tab.h, y.output, y.o, lex.yy.c, l.o, a.exe, a.out, 22201643_log.txt
```

