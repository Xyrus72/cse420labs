#include<bits/stdc++.h> // Includes all standard C++ libraries (string, iostream, fstream, etc.)
using namespace std;

/*
 * [TOPIC: symbol_info / token attribute / lexeme vs token]
 * symbol_info: A "parcel box" that carries data from the Lexer (.l) to the Parser (.y)
 * and up the parse tree.
 * WHY: Yacc/Bison only passes a single int by default. We need both the text and type.
 * WITHOUT IT: We could not pass lexemes like "sum" or "3.14159E-10" from .l to .y.
 * Example: When the parser matches "sum=0;", it creates symbol_info("sum=0;", "expr_stmt").
 */
class symbol_info
{
private:
    string symbol_name; // Actual word/code (Example: "sum", "10", "sum=0;")
    string symbol_type; // Category/type name (Example: "ID", "CONST_INT", "expr_stmt")

public:
    // Constructor: fills the box. Example: new symbol_info("sum", "ID")
    symbol_info(string n, string t)
    {
        symbol_name = n;
        symbol_type = t;
    }

    // Getter for the word/code. Example: returns "sum"
    string getnameofsymbol()
    {
        return symbol_name;
    }

    // Getter for the type. Example: returns "ID"
    string gettypeofsymbol()
    {
        return symbol_type;
    }

};
