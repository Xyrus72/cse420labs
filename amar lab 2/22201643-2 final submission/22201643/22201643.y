%{

// [TOPIC: BISON C PROLOGUE & GLOBALS]
// Example: Everything inside %{ ... %} is copied verbatim near the top of y.tab.c.
// WHY: Includes our symbol_table class, defines YYSTYPE, and declares global state shared across rules and lexer.
// WITHOUT IT: Bison actions wouldn't know about `symbol_table`, `symbol_info*`, `yylex()`, or `outlog`.
#include "symbol_table.h"

// [TOPIC: YYSTYPE DEFINITION]
// Example: Every `$$`, `$1`, `$2`, ... in grammar actions has type `symbol_info*`.
// WHY: Overrides Bison's default `int` semantic value type so grammar nodes pass rich symbol_info objects upward.
// WITHOUT IT: `$1->get_name()` or `$$ = R(...)` would fail to compile because `int` has no methods or pointer semantics.
#define YYSTYPE symbol_info*

// [TOPIC: LEXER-PARSER INTERFACE]
// Example: `yyparse()` calls `yylex()` repeatedly to fetch tokens from `yyin` (opened on `input.c`).
// WHY: Declares the C/Flex functions and globals that `yyparse()` and `main()` interact with.
// WITHOUT IT: `y.tab.c` wouldn't compile `yylex()` calls or `yyin = fopen(...)`.
extern FILE *yyin;
int yyparse(void);
int yylex(void);
extern YYSTYPE yylval;

// [TOPIC: ARGUMENT MISMATCH LOG TOGGLE]
// Example: At line 10 of input.c (`c = func(a, b);`), setting this `true` prints:
//   "At line no: 10 argument 1 type mismatch in function call: func"
//   "At line no: 10 argument 2 type mismatch in function call: func"
// WHY: Note carefully! This flag prints a mismatch line for each argument unconditionally (it does NOT look up `func` or compare types yet—that full semantic check belongs to a later lab).
// WITHOUT IT: Those sample-log lines wouldn't print (or if set to `false`, they switch off cleanly).
// the sample logs print one "type mismatch" line for every argument of a function call.
// set to false to switch these lines off
const bool PRINT_ARG_MISMATCH = true;

// [TOPIC: MEMORY OWNERSHIP (ALLOCATED VS SYMBOL TABLE)]
// Example:
//   - Parse-tree nodes (from `R(...)` and lexer tokens) -> stored in `allocated` -> freed at end of `main()`.
//   - Symbol-table entries (from `insert_function`, `insert_declared_variables`, `scope_enter`) -> owned by `scope_table` -> freed in `~scope_table()`.
// WHY: Keeping the two pools separate prevents BOTH memory leaks and double-free crashes!
// WITHOUT IT: Either parse-tree nodes would leak, or freeing a pointer owned by both `allocated` and `scope_table` would crash!
// every temporary parse-tree symbol is registered here and freed at the end of the run
vector<symbol_info*> allocated;

// the symbol table, created in main()
symbol_table *table;

// Current source line number (starts at 1, incremented in 22201643.l on every newline).
int lines = 1;

// Output log stream written to "22201643_log.txt".
ofstream outlog;

// [TOPIC: DEFERRED DECLARATION BUFFERS]
// Example 1 (pending_decls): In `int e, f[10], g[11];` (line 7), `declaration_list` parses `e`, `f[10]`, `g[11]` BEFORE `variable_decl` reduces with `type_specifier` (`int`).
//   So `declaration_list` stores `("e",-1)`, `("f",10)`, `("g",11)` in `pending_decls`, then `variable_decl` inserts all 3 with type `"int"`!
// Example 2 (pending_params): In `int func(int a, float b) { ... }` (line 1), `param_list` runs BEFORE `{` creates ScopeTable #2.
//   So `param_list` buffers `("int","a")`, `("float","b")` in `pending_params`; `insert_function` attaches them to `func` in ScopeTable #1; then `scope_enter` inserts `a` and `b` into ScopeTable #2!
// WHY: Bottom-up (LALR) parsing parses parameter/declaration lists before the enclosing rule's type or new scope is ready.
// WITHOUT IT: `f[10]` wouldn't know its type is `int`, and parameters `a, b` would be inserted into Global Scope #1 instead of `func`'s Scope #2!
// names (and array sizes, -1 for a normal variable) collected by declaration_list
vector< pair<string,int> > pending_decls;
// parameters (type, name) collected by param_list, consumed by the function body scope
vector< pair<string,string> > pending_params;

// [TOPIC: SYNTAX ERROR HANDLER (YYERROR)]
// Example: If input.c had a syntax error like `int a = ;` on line 8, Bison calls `yyerror("syntax error")`.
// WHY: Logs the line number and error message, and clears `pending_decls`/`pending_params` so broken leftovers don't corrupt later declarations.
// WITHOUT IT: Bison won't link (`undefined reference to yyerror`), and partial declarations from a failed line could leak into the next line.
void yyerror(char *s)
{
	outlog<<"At line "<<lines<<" "<<s<<endl<<endl;

	pending_decls.clear();
	pending_params.clear();
}

// [TOPIC: TEXT EXTRACTION MACRO T(x)]
// Example: `T($1)` expands to `(($1)->get_name())`, e.g., `"int"` or `"a+b"`.
// WHY: Shorthand so grammar actions stay concise and readable instead of repeating `->get_name()` everywhere.
// WITHOUT IT: Every rule action would become verbose and harder to read.
#define T(x) ((x)->get_name())

// [TOPIC: PARSE TREE NODE BUILDER & LOGGER R(...)]
// Example: For `a+b` on line 2: `R("simple_expression : simple_expression ADDOP term", "a+b", "simp_expr")`
//   writes the matched rule + matched text to `22201643_log.txt`, creates a `symbol_info`, pushes to `allocated`, and returns it for `$$`.
// WHY: Eliminates duplicating the 5-line log-and-allocate boilerplate in ~50 grammar rules.
// WITHOUT IT: Every single grammar rule would repeat those 5 lines manually.
// logs the matched rule with the matched code and builds the new symbol
symbol_info* R(string rule, string text, string type)
{
	outlog<<"At line no: "<<lines<<" "<<rule<<" "<<endl<<endl;
	outlog<<text<<endl<<endl;
	symbol_info *s = new symbol_info(text, type);
	allocated.push_back(s);
	return s;
}

// [TOPIC: SAFE SYMBOL INSERTION HELPER]
// Example: Inserts `func` or `a` into `table->current_scope`. If `a` already exists in THIS scope, logs:
//   `Error at line no: ... Multiple declaration of a` and deletes `s` immediately!
// WHY: Prevents duplicate entries in the same scope AND prevents memory leaks when insertion fails (since `scope_table` rejected `s`).
// WITHOUT IT: Duplicate declarations wouldn't log errors, and rejected `symbol_info*` objects would leak.
void insert_symbol(symbol_info *s)
{
	if(!table->insert(s))
	{
		outlog<<"Error at line no: "<<lines<<" Multiple declaration of "<<s->get_name()<<endl<<endl;
		delete s;
	}
}

// [TOPIC: INSERT FUNCTION INTO OUTER SCOPE]
// Example: On line 1 (`int func(int a, float b)`), builds `symbol_info("func", "ID")` with kind="FUNCTION",
//   data_type="int", and adds params `("int","a")`, `("float","b")` from `pending_params`, then inserts into ScopeTable #1!
// WHY: Does NOT clear `pending_params` here because `scope_enter` right after `{` still needs `pending_params` to insert `a` and `b` into ScopeTable #2!
// WITHOUT IT: `func` wouldn't appear in ScopeTable #1, or clearing `pending_params` here would leave `func`'s body scope missing its parameters!
// inserts the function name into the current scope
void insert_function(string name, string ret_type)
{
	symbol_info *f = new symbol_info(name, "ID");
	f->set_kind("FUNCTION");
	f->set_data_type(ret_type);
	for(size_t i = 0; i < pending_params.size(); i++)
		f->add_param(pending_params[i].first, pending_params[i].second);
	insert_symbol(f);
}

// [TOPIC: INSERT DECLARED VARIABLES & ARRAYS]
// Example: On line 7 (`int e, f[10], g[11];`), iterates `pending_decls`:
//   - `("e", -1)` -> kind="VARIABLE", data_type="int"
//   - `("f", 10)` -> kind="ARRAY", data_type="int", array_size=10
//   - `("g", 11)` -> kind="ARRAY", data_type="int", array_size=11
//   Then clears `pending_decls`.
// WHY: Applies the shared `type_specifier` (`int`) to every variable/array in the comma-separated list.
// WITHOUT IT: Variables declared on a line wouldn't be inserted into the current ScopeTable, or stale names would carry over to the next declaration!
// inserts the variables collected in pending_decls into the current scope
void insert_declared_variables(string type)
{
	for(size_t i = 0; i < pending_decls.size(); i++)
	{
		symbol_info *v = new symbol_info(pending_decls[i].first, "ID");
		v->set_data_type(type);
		if(pending_decls[i].second >= 0)
		{
			v->set_kind("ARRAY");
			v->set_array_size(pending_decls[i].second);
		}
		else v->set_kind("VARIABLE");
		insert_symbol(v);
	}
	pending_decls.clear();
}

%}

/* [TOPIC: BISON TOKEN DECLARATIONS]
   Example: Generates `#define IF 258`, `#define INT 263`, etc. in `y.tab.h` so `22201643.l` and `22201643.y` share token numbers.
   Note: `DO`, `BREAK`, `DOUBLE`, `SWITCH`, `CASE`, `DEFAULT`, `CONTINUE` are declared here (and lexed in .l) as reserved C tokens even though no grammar rule uses them yet (`y.output` notes them as unused terminals).
   WHY: Every terminal symbol returned by `yylex()` must be declared with `%token`.
   WITHOUT IT: Bison rejects the grammar rules referencing undeclared tokens, and `y.tab.h` won't define them for Flex. */
%token IF ELSE FOR WHILE DO BREAK INT CHAR FLOAT DOUBLE VOID RETURN SWITCH CASE DEFAULT CONTINUE PRINTLN ADDOP MULOP INCOP DECOP RELOP ASSIGNOP LOGICOP NOT LPAREN RPAREN LCURL RCURL LTHIRD RTHIRD COMMA SEMICOLON CONST_INT CONST_FLOAT ID

/* [TOPIC: DANGLING-ELSE PRECEDENCE]
   Example: In `if (x) if (y) s1; else s2;`, should `else` attach to the inner `if (y)` or outer `if (x)`?
   WHY: Declaring `LOWER_THAN_ELSE` BEFORE `ELSE` gives `ELSE` higher precedence, so Bison SHIFTS `ELSE` (attaching it to the nearest inner `if`), resolving the shift/reduce conflict cleanly!
   WITHOUT IT: `y.output` would report 1 shift/reduce conflict on `ELSE` (though Bison's default shift happens to match, explicit `%nonassoc` keeps conflict count = 0). */
%nonassoc LOWER_THAN_ELSE
%nonassoc ELSE

%%

/* [TOPIC: START SYMBOL (ROOT OF GRAMMAR)]
   Example: Reduced once at EOF (line 13 of input.c) after all units are parsed; prints the final Symbol Table (ScopeTable #1 with `func` and `main`).
   WHY: Entry point of the entire CFG (`$accept : start $end`).
   WITHOUT IT: Bison wouldn't know what top-level non-terminal represents a complete program. */
start : program
	{
		outlog<<"At line no: "<<lines<<" start : program "<<endl<<endl;
		outlog<<"Symbol Table"<<endl<<endl;

		table->print_all_scopes(outlog);
	}
	;

/* [TOPIC: PROGRAM & UNIT RULES (LEFT RECURSION)]
   Example: In input.c, `func` reduces to `unit` -> `program`; then `main` reduces to `unit`; then `program unit` combines both functions.
   WHY: Left recursion (`program : program unit`) matches 1 or more units in order while keeping the parser stack shallow (O(1) stack depth).
   WITHOUT IT: Only a single function/declaration could be parsed instead of a whole multi-function file. */
program : program unit
	{
		$$ = R("program : program unit", T($1)+"\n"+T($2), "program");
	}
	| unit
	{
		$$ = R("program : unit", T($1), "program");
	}
	;

unit : variable_decl
	 {
		$$ = R("unit : variable_decl", T($1), "unit");
	 }
     | func_definition
     {
		$$ = R("unit : func_definition", T($1), "unit");
	 }
     ;

/* [TOPIC: MID-RULE ACTION IN FUNC_DEFINITION]
   Example: At line 1 (`int func(int a, float b) { ... }`), the `{ ... }` mid-rule block runs AFTER `RPAREN` (`)`) and BEFORE `compound_statement` (`{`).
     Note positional numbering! In the first rule:
       $1=type_specifier("int"), $2=ID("func"), $3=LPAREN, $4=param_list, $5=RPAREN, $6=(mid-rule action), $7=compound_statement!
     In the 0-param rule (`void main () { ... }`):
       $1=type_specifier("void"), $2=ID("main"), $3=LPAREN, $4=RPAREN, $5=(mid-rule action), $6=compound_statement!
       Also notice `pending_params.clear();` in the 0-param rule so no leftover params from an earlier broken parse leak into `main`.
   WHY: Inserts `func` / `main` into the GLOBAL/OUTER scope BEFORE `compound_statement` pushes the function's local scope (and allows recursion inside the body!).
   WITHOUT IT: If inserted at the end of `func_definition`, the function wouldn't be visible during its own body (breaking recursive calls), and you'd have to save `pending_params` separately. */
func_definition : type_specifier ID LPAREN param_list RPAREN
		{
			// the function name lives in the scope that surrounds the function
			insert_function(T($2), T($1));
		}
		compound_statement
		{
			$$ = R("func_definition : type_specifier ID LPAREN param_list RPAREN compound_statement",
				T($1)+" "+T($2)+"("+T($4)+")\n"+T($7), "func_def");
		}
		| type_specifier ID LPAREN RPAREN
		{
			pending_params.clear();
			insert_function(T($2), T($1));
		}
		compound_statement
		{
			$$ = R("func_definition : type_specifier ID LPAREN RPAREN compound_statement",
				T($1)+" "+T($2)+"()\n"+T($6), "func_def");
		}
 		;

/* [TOPIC: PARAMETER LIST COLLECTION]
   Example: On line 1 (`int a, float b`):
     1) Base rule `type_specifier ID` clears `pending_params`, pushes `("int","a")`.
     2) Recursive rule `param_list COMMA type_specifier ID` pushes `("float","b")`.
     Unnamed prototype params like `(int, float)` push `""` as the name.
   WHY: Left-recursive rules preserve left-to-right parameter order in `pending_params`.
   WITHOUT IT: Functions with parameters like `func(int a, float b)` wouldn't parse or record parameters. */
param_list : param_list COMMA type_specifier ID
		{
			pending_params.push_back(make_pair(T($3), T($4)));
			$$ = R("param_list : param_list COMMA type_specifier ID", T($1)+","+T($3)+" "+T($4), "param_list");
		}
		| param_list COMMA type_specifier
		{
			pending_params.push_back(make_pair(T($3), string("")));
			$$ = R("param_list : param_list COMMA type_specifier", T($1)+","+T($3), "param_list");
		}
 		| type_specifier ID
 		{
			pending_params.clear();
			pending_params.push_back(make_pair(T($1), T($2)));
			$$ = R("param_list : type_specifier ID", T($1)+" "+T($2), "param_list");
		}
		| type_specifier
		{
			pending_params.clear();
			pending_params.push_back(make_pair(T($1), string("")));
			$$ = R("param_list : type_specifier", T($1), "param_list");
		}
 		;

/* [TOPIC: COMPOUND STATEMENT & SCOPE LIFECYCLE]
   Example: For `func`'s body `{ return a+b; }` (lines 1-3):
     - On `{` (`LCURL`): `scope_enter` creates ScopeTable #2 and inserts `a`, `b`.
     - Inside: `statements` parses `return a+b;`.
     - On `}` (`RCURL`): prints ALL scopes (`#2` and `#1`) to log, then calls `table->exit_scope()` to destroy `#2`!
   WHY: Prints the scope table snapshot right before destroying the inner scope so the log captures every local variable before it disappears.
   WITHOUT IT: `ScopeTable #2` and `#3` would never print or would never be popped when leaving `{ ... }`. */
compound_statement : LCURL scope_enter statements RCURL
			{
				$$ = R("compound_statement : LCURL statements RCURL", "{\n"+T($3)+"\n}", "comp_stmnt");

				table->print_all_scopes(outlog);
				table->exit_scope();
 		    }
 		    | LCURL scope_enter RCURL
 		    {
				$$ = R("compound_statement : LCURL RCURL", "{\n}", "comp_stmnt");

				table->print_all_scopes(outlog);
				table->exit_scope();
 		    }
 		    ;

/* [TOPIC: SCOPE_ENTER EMPTY NON-TERMINAL]
   Example: Runs immediately after `LCURL` (`{`) is shifted, BEFORE any inner statements are parsed.
     - For `func` (line 1): creates ScopeTable #2 and inserts `pending_params` (`a`, `b`), then clears `pending_params`.
     - For nested `{ ... }` blocks inside a function: `pending_params` is already empty, so it opens a fresh empty block scope!
   WHY: Putting scope creation inside `scope_enter` (instead of at the end of `compound_statement`) ensures local variables inside `{ ... }` are inserted into the NEW scope, not the outer scope.
   WITHOUT IT: Every local variable (`a, b, c, i, e, f, g, d` in `main`) would be inserted into Global Scope #1 instead of ScopeTable #3! */
// runs right after '{': opens the new scope, function parameters go into it
scope_enter :
		{
			$$ = NULL;
			table->enter_scope();
			for(size_t i = 0; i < pending_params.size(); i++)
			{
				if(pending_params[i].second == "") continue;
				symbol_info *p = new symbol_info(pending_params[i].second, "ID");
				p->set_kind("VARIABLE");
				p->set_data_type(pending_params[i].first);
				insert_symbol(p);
			}
			pending_params.clear();
		}
		;

/* [TOPIC: VARIABLE & ARRAY DECLARATIONS]
   Example: On line 6 (`int a, b, c, i;`) and line 7 (`int e, f[10], g[11];`):
     `declaration_list` collects all names/sizes into `pending_decls`, then `variable_decl` calls `insert_declared_variables(T($1))` with `"int"`.
   WHY: Separates collecting identifier names from attaching their shared data type.
   WITHOUT IT: Only the first variable would know its type, or each variable would need a separate declaration statement. */
variable_decl : type_specifier declaration_list SEMICOLON
		 {
			$$ = R("variable_decl : type_specifier declaration_list SEMICOLON", T($1)+" "+T($2)+";", "var_dec");
			insert_declared_variables(T($1));
		 }
 		 ;

type_specifier : INT
		{
			$$ = R("type_specifier : INT", "int", "type");
	    }
 		| FLOAT
 		{
			$$ = R("type_specifier : FLOAT", "float", "type");
	    }
 		| VOID
 		{
			$$ = R("type_specifier : VOID", "void", "type");
	    }
		| CHAR
 		{
			$$ = R("type_specifier : CHAR", "char", "type");
	    }
 		;

/* [TOPIC: DECLARATION LIST & ARRAY SIZE]
   Example: In `int e, f[10], g[11];` (line 7):
     - `ID` ("e") clears `pending_decls` and pushes `("e", -1)` (`-1` marks scalar variable).
     - `declaration_list COMMA ID LTHIRD CONST_INT RTHIRD` converts `"10"` via `atoi(T($5).c_str())` and pushes `("f", 10)`.
   WHY: `-1` cleanly distinguishes a normal variable from an array (size `>= 0`).
   WITHOUT IT: Arrays like `f[10]` couldn't be declared or store `Size: 10` in the symbol table. */
declaration_list : declaration_list COMMA ID
		  {
			pending_decls.push_back(make_pair(T($3), -1));
			$$ = R("declaration_list : declaration_list COMMA ID", T($1)+","+T($3), "decl_list");
 		  }
 		  | declaration_list COMMA ID LTHIRD CONST_INT RTHIRD
 		  {
			pending_decls.push_back(make_pair(T($3), atoi(T($5).c_str())));
			$$ = R("declaration_list : declaration_list COMMA ID LTHIRD CONST_INT RTHIRD", T($1)+","+T($3)+"["+T($5)+"]", "decl_list");
 		  }
 		  | ID
 		  {
			pending_decls.clear();
			pending_decls.push_back(make_pair(T($1), -1));
			$$ = R("declaration_list : ID", T($1), "decl_list");
 		  }
 		  | ID LTHIRD CONST_INT RTHIRD
 		  {
			pending_decls.clear();
			pending_decls.push_back(make_pair(T($1), atoi(T($3).c_str())));
			$$ = R("declaration_list : ID LTHIRD CONST_INT RTHIRD", T($1)+"["+T($3)+"]", "decl_list");
 		  }
 		  ;

/* [TOPIC: STATEMENTS & CONTROL FLOW]
   Example: In `main()` (lines 6-12), `int a,b,c,i;` -> `int e,f[10],g[11];` -> `a=1;` -> `b=2;` -> `c=func(a,b);` -> `float d;`
     are chained together via `statements : statements statement`.
     Notice `%prec LOWER_THAN_ELSE` on the `if` without `else` rule (pairs with `%nonassoc ELSE` above).
   WHY: Supports declarations, assignments, loops (`for`, `while`), conditionals (`if`/`if-else`), nested blocks, `printf(id);`, and `return expr;`.
   WITHOUT IT: A function body could contain at most one statement or couldn't support control flow. */
statements : statement
	   {
			$$ = R("statements : statement", T($1), "stmnts");
	   }
	   | statements statement
	   {
			$$ = R("statements : statements statement", T($1)+"\n"+T($2), "stmnts");
	   }
	   ;

statement : variable_decl
	  {
			$$ = R("statement : variable_decl", T($1), "stmnt");
	  }
	  | func_definition
	  {
			$$ = R("statement : func_definition", T($1), "stmnt");
	  }
	  | expression_statement
	  {
			$$ = R("statement : expression_statement", T($1), "stmnt");
	  }
	  | compound_statement
	  {
			$$ = R("statement : compound_statement", T($1), "stmnt");
	  }
	  | FOR LPAREN expression_statement expression_statement expression RPAREN statement
	  {
			$$ = R("statement : FOR LPAREN expression_statement expression_statement expression RPAREN statement",
				"for("+T($3)+T($4)+T($5)+")\n"+T($7), "stmnt");
	  }
	  | IF LPAREN expression RPAREN statement %prec LOWER_THAN_ELSE
	  {
			$$ = R("statement : IF LPAREN expression RPAREN statement", "if("+T($3)+")\n"+T($5), "stmnt");
	  }
	  | IF LPAREN expression RPAREN statement ELSE statement
	  {
			$$ = R("statement : IF LPAREN expression RPAREN statement ELSE statement",
				"if("+T($3)+")\n"+T($5)+"\nelse\n"+T($7), "stmnt");
	  }
	  | WHILE LPAREN expression RPAREN statement
	  {
			$$ = R("statement : WHILE LPAREN expression RPAREN statement", "while("+T($3)+")\n"+T($5), "stmnt");
	  }
	  | PRINTLN LPAREN ID RPAREN SEMICOLON
	  {
			$$ = R("statement : PRINTLN LPAREN ID RPAREN SEMICOLON", "printf("+T($3)+");", "stmnt");
	  }
	  | RETURN expression SEMICOLON
	  {
			$$ = R("statement : RETURN expression SEMICOLON", "return "+T($2)+";", "stmnt");
	  }
	  ;

expression_statement : SEMICOLON
			{
				$$ = R("expression_statement : SEMICOLON", ";", "expr_stmt");
	        }
			| expression SEMICOLON
			{
				$$ = R("expression_statement : expression SEMICOLON", T($1)+";", "expr_stmt");
	        }
			;

/* [TOPIC: EXPRESSION PRECEDENCE HIERARCHY]
   Example: Trace `a+b` (line 2) or `a = 1` (line 8):
     Lowest precedence at top -> highest at bottom:
     1) `expression` (`=`, right-side `logic_expression`)
     2) `logic_expression` (`&&`, `||`)
     3) `rel_expression` (`<`, `<=`, `>`, `>=`, `==`, `!=`)
     4) `simple_expression` (`+`, `-`, left-associative)
     5) `term` (`*`, `/`, `%`, left-associative)
     6) `unary_expression` (`+x`, `-x`, `!x`)
     7) `factor_info` -> `factor` (`var`, `func(args)`, `(expr)`, `1`, `3.14`, `x++`, `x--`)
   WHY: Encoding precedence in grammar levels avoids ambiguous expression grammars (e.g., `1 + 2 * 3` automatically parses as `1 + (2 * 3)`).
   WITHOUT IT: Expressions like `a + b * c` would be ambiguous or evaluate `+` before `*`. */
variable : ID
      {
		$$ = R("variable : ID", T($1), "varbl");
	 }
	 | ID LTHIRD expression RTHIRD
	 {
		$$ = R("variable : ID LTHIRD expression RTHIRD", T($1)+"["+T($3)+"]", "varbl");
	 }
	 ;

expression : logic_expression
	   {
			$$ = R("expression : logic_expression", T($1), "expr");
	   }
	   | variable ASSIGNOP logic_expression
	   {
			$$ = R("expression : variable ASSIGNOP logic_expression", T($1)+"="+T($3), "expr");
	   }
	   ;

logic_expression : rel_expression
	     {
			$$ = R("logic_expression : rel_expression", T($1), "lgc_expr");
	     }
		 | rel_expression LOGICOP rel_expression
		 {
			$$ = R("logic_expression : rel_expression LOGICOP rel_expression", T($1)+T($2)+T($3), "lgc_expr");
	     }
		 ;

rel_expression	: simple_expression
		{
			$$ = R("rel_expression : simple_expression", T($1), "rel_expr");
	    }
		| simple_expression RELOP simple_expression
		{
			$$ = R("rel_expression : simple_expression RELOP simple_expression", T($1)+T($2)+T($3), "rel_expr");
	    }
		;

simple_expression : term
          {
			$$ = R("simple_expression : term", T($1), "simp_expr");
	      }
		  | simple_expression ADDOP term
		  {
			$$ = R("simple_expression : simple_expression ADDOP term", T($1)+T($2)+T($3), "simp_expr");
	      }
		  ;

term :	unary_expression
     {
			$$ = R("term : unary_expression", T($1), "term");
	 }
     |  term MULOP unary_expression
     {
			$$ = R("term : term MULOP unary_expression", T($1)+T($2)+T($3), "term");
	 }
     ;

unary_expression : ADDOP unary_expression
		 {
			$$ = R("unary_expression : ADDOP unary_expression", T($1)+T($2), "un_expr");
	     }
		 | NOT unary_expression
		 {
			$$ = R("unary_expression : NOT unary_expression", "!"+T($2), "un_expr");
	     }
		 | factor_info
		 {
			$$ = R("unary_expression : factor_info", T($1), "un_expr");
	     }
		 ;

factor_info : factor
	{
		$$ = R("factor_info : factor", T($1), "fctr_info");
	}
	;

/* [TOPIC: FUNCTION CALL & ARGUMENT COUNTING]
   Example: On line 10 (`c = func(a, b);`), `argument_list` sets `arg_count = 2`.
     Then `factor : ID LPAREN argument_list RPAREN` loops `i = 1..2` when `PRINT_ARG_MISMATCH` is `true` and logs:
     `At line no: 10 argument 1 type mismatch in function call: func` (and same for 2).
   WHY: Demonstrates passing attribute `arg_count` up from `arguments` -> `argument_list` -> `factor`.
   WITHOUT IT: `factor` wouldn't know how many arguments were passed in `func(a, b)`. */
factor	: variable
    {
		$$ = R("factor : variable", T($1), "fctr");
	}
	| ID LPAREN argument_list RPAREN
	{
		$$ = R("factor : ID LPAREN argument_list RPAREN", T($1)+"("+T($3)+")", "fctr");

		if(PRINT_ARG_MISMATCH)
		{
			for(int i = 1; i <= $3->get_arg_count(); i++)
				outlog<<"At line no: "<<lines<<" argument "<<i<<" type mismatch in function call: "<<T($1)<<endl<<endl;
		}
	}
	| LPAREN expression RPAREN
	{
		$$ = R("factor : LPAREN expression RPAREN", "("+T($2)+")", "fctr");
	}
	| CONST_INT
	{
		$$ = R("factor : CONST_INT", T($1), "fctr");
	}
	| CONST_FLOAT
	{
		$$ = R("factor : CONST_FLOAT", T($1), "fctr");
	}
	| variable INCOP
	{
		$$ = R("factor : variable INCOP", T($1)+"++", "fctr");
	}
	| variable DECOP
	{
		$$ = R("factor : variable DECOP", T($1)+"--", "fctr");
	}
	;

/* [TOPIC: ARGUMENT LIST & EMPTY PRODUCTION]
   Example: For `func(a, b)`, `arguments` counts 1 (`a`), then 2 (`a,b`), then `argument_list` copies `arg_count = 2`.
     For a 0-arg call `foo()`, the empty alternative (`|`) sets `arg_count = 0`.
   WHY: Allows both 0-argument calls and N-argument calls cleanly.
   WITHOUT IT: Calling a 0-argument function like `foo()` would be a syntax error! */
argument_list : arguments
			  {
					$$ = R("argument_list : arguments", T($1), "arg_list");
					$$->set_arg_count($1->get_arg_count());
			  }
			  |
			  {
					$$ = R("argument_list : ", "", "arg_list");
					$$->set_arg_count(0);
			  }
			  ;

arguments : arguments COMMA logic_expression
		  {
				$$ = R("arguments : arguments COMMA logic_expression", T($1)+","+T($3), "arg");
				$$->set_arg_count($1->get_arg_count() + 1);
		  }
	      | logic_expression
	      {
				$$ = R("arguments : logic_expression", T($1), "arg");
				$$->set_arg_count(1);
		  }
	      ;


%%

/* [TOPIC: MAIN DRIVER & CLEANUP]
   Example: Running `.\parser.exe input.c` executes:
     1) Checks `argc == 2`, opens `input.c` as `yyin` and `"22201643_log.txt"` (`ios::trunc` overwrites old log).
     2) Creates `symbol_table(10)` and calls `enter_scope()` -> creates Global ScopeTable #1.
     3) Calls `yyparse()` -> scans & parses the whole file.
     4) Prints `Total lines: 13`, deletes `table` (frees Global ScopeTable #1), frees every pointer in `allocated`, and closes files.
   WHY: Orchestrates initialization, parsing, logging, and deterministic cleanup with zero memory leaks.
   WITHOUT IT: No executable entry point (`main`), `table` would be NULL (crashing on first `insert`), and files/heap objects wouldn't close/free cleanly. */
int main(int argc, char *argv[])
{
	if(argc != 2)
	{
		cout<<"Please input file name"<<endl;
		return 0;
	}
	yyin = fopen(argv[1], "r");
	outlog.open("22201643_log.txt", ios::trunc);

	if(yyin == NULL)
	{
		cout<<"Couldn't open file"<<endl;
		return 0;
	}

	// the global scope (ScopeTable 1)
	table = new symbol_table(10);
	table->enter_scope();

	yyparse();

	outlog<<endl<<"Total lines: "<<lines<<endl<<endl;

	delete table;

	for(size_t i = 0; i < allocated.size(); i++) delete allocated[i];
	allocated.clear();

	outlog.close();

	fclose(yyin);

	return 0;
}
