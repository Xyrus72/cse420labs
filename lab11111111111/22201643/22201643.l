%option noyywrap /* [TOPIC: noyywrap / EOF] WHY: Stop at EOF automatically. WITHOUT IT: Linker error for missing yywrap() unless -lfl is used. */

%{
#include<bits/stdc++.h>      // Standard C++ headers

#include"symbol_info.h"      // Custom class to hold lexeme name and type

#define YYSTYPE symbol_info* // [TOPIC: YYSTYPE / yylval] WHY: Carry lexeme+type. WITHOUT IT: yylval defaults to int, causing type errors.

#include "y.tab.h"           // [TOPIC: y.tab.h / -d flag] WHY: Imports token IDs (IF, ID...) from .y. WITHOUT IT: All token names are undeclared.

extern YYSTYPE yylval;       // Global variable defined in y.tab.c to pass token data to parser

using namespace std;

void yyerror(char *);        // Error handler defined in 22201643.y

string loglist;              // Temporary string for formatting log messages

extern int line_num;         // Line counter defined in 22201643.y

extern ofstream outlog;      // Output log file stream defined in 22201643.y

/*
 * [TOPIC: RET macro / yytext / yylval / stringizing]
 * RET(T) macro:
 * 1. Creates a symbol_info object with (yytext, "T") (#T stringizes T).
 * 2. Stores it in yylval so the parser can access it via $1, $2, etc.
 * 3. Logs the token and lexeme to outlog.
 * 4. Returns token T to yyparse().
 * WHY do{...}while(0): Makes RET(T); behave like one safe statement.
 * WITHOUT IT: Using RET(T); inside an if/else without {} would cause a syntax/logic bug.
 */
#define RET(T) do { \
    symbol_info *s = new symbol_info((string)yytext, #T); \
    yylval = (YYSTYPE)s; \
    loglist = "Line no " + to_string(line_num) + ": Token <" #T "> Lexeme " + yytext + " found" + "\n" + "\n"; \
    outlog << loglist; \
    return T; \
} while(0)

%}

 /* [TOPIC: regex / regular definitions / identifier / float / integer] Regular Definitions (named regex shortcuts) */

delim	 [ \t\v\r\f]         /* Single whitespace character (space, tab, vtab, CR, form feed) */

/* regular expressions for whitespace and newline */
ws		 {delim}+            /* One or more whitespace characters */

newline  \n                  /* Single newline character */

letter_	 [A-Za-z_]           /* Any letter or underscore */
digit	 [0-9]               /* Any digit 0-9 */

/* regular expressions for id, float and integers */
id		 {letter_}({letter_}|{digit})* /* Identifier: starts with letter/_, then letters/_/digits. Example: sum, _x, var1 (NOT 1var) */
exp		 [Ee][+-]?{digit}+             /* Scientific exponent. Example: E-10, e+5, e2 */
integer	 {digit}+                      /* Whole number. Example: 0, 10, 42 */
float	 ({digit}*\.{digit}+({exp})?)|({digit}+\.({exp})?)|({digit}+{exp}) /* Decimal/scientific float. Example: .5, 3.14159E-10, 5., 2e5 */

%%

{ws}		{ /* ignore whitespace */ }
{newline}	{ line_num++; /* increment line counter on each newline */ }

"//".*		{ /* ignore single-line comment. Example: // hello world */ }
"/*"([^*]|\*+[^*/])*\*+"/"	{
				/* ignore multi-line comment (Example: /* line 1 \n line 2 * /) and count newlines inside it */
				for(int i = 0; yytext[i]; i++) if(yytext[i] == '\n') line_num++;
			}

 /* [TOPIC: keyword vs id / rule order / tie breaking] Keywords: WHY BEFORE {id}? Flex picks the FIRST rule on a tie. WITHOUT IT: "if" would become ID instead of IF! */
if          { RET(IF); }
else        { RET(ELSE); }
for         { RET(FOR); }
while       { RET(WHILE); }
do          { RET(DO); }
break       { RET(BREAK); }
int         { RET(INT); }
char        { RET(CHAR); }
float       { RET(FLOAT); }
double      { RET(DOUBLE); }
void        { RET(VOID); }
switch      { RET(SWITCH); }
case        { RET(CASE); }
default     { RET(DEFAULT); }
continue    { RET(CONTINUE); }
goto        { RET(GOTO); }
return      { RET(RETURN); }
printf      { RET(PRINTLN); }

 /* Identifiers and numeric constants */
{id}        { RET(ID); }
{integer}   { RET(CONST_INT); }
{float}     { RET(CONST_FLOAT); }

 /* [TOPIC: longest match / maximal munch / operators] Operators: WHY longest-match matters? WITHOUT IT: "++" would split into two ADDOP ("+"), "==" into two ASSIGNOP ("="). */
"+"|"-"	    { RET(ADDOP); }
"*"|"/"|"%"	{ RET(MULOP); }
"++"        { RET(INCOP); }
"--"        { RET(DECOP); }
"<"|">"|"=="|"<="|">="|"!="	{ RET(RELOP); }
"="         { RET(ASSIGNOP); }
"&&"|"||"   { RET(LOGICOP); }
"!"         { RET(NOT); }
"("         { RET(LPAREN); }
")"         { RET(RPAREN); }
"{"         { RET(LCURL); }
"}"         { RET(RCURL); }
"["         { RET(LTHIRD); }
"]"         { RET(RTHIRD); }
","         { RET(COMMA); }
":"         { RET(COLON); }
";"         { RET(SEMICOLON); }

 /* Catch-all rule: any unrecognized character (Example: @ or $) logs a lexical error */
.           {
                loglist = "Error at line no " + to_string(line_num) + ": Unrecognized character " + yytext + "\n" + "\n";
                outlog << loglist;
            }

%%
