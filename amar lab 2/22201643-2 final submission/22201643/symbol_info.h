// [TOPIC: INCLUDE GUARDS]
// Example: When both 22201643.l and 22201643.y (via symbol_table.h) include symbol_info.h,
//          this #ifndef / #define / #endif block ensures the class is defined only once.
// WHY: Prevents "redefinition of class symbol_info" compiler errors.
// WITHOUT IT: Compiling fails whenever two headers include symbol_info.h in the same translation unit.
#ifndef SYMBOL_INFO_H
#define SYMBOL_INFO_H

// [TOPIC: STANDARD LIBRARY HEADERS]
// Example: Gives us std::string, std::vector, std::list, std::ofstream, to_string(), etc.
// WHY: <bits/stdc++.h> is a GCC/MinGW convenience header that includes all C++ standard headers at once.
// WITHOUT IT: string, vector, and other standard types would not compile (and on non-GCC compilers like MSVC, you'd replace it with <string>, <vector>, <iostream>, etc.).
#include<bits/stdc++.h>
using namespace std;

// [TOPIC: SYMBOL INFO CLASS]
// Example: Represents ONE identifier/token/parse-tree node, such as:
//   - A variable: name="a", type="ID", kind="VARIABLE", data_type="int"
//   - An array:    name="f", type="ID", kind="ARRAY", data_type="int", array_size=10
//   - A function:  name="func", type="ID", kind="FUNCTION", data_type="int", param_types={"int","float"}, param_names={"a","b"}
//   - A parse node: name="a+b", type="simp_expr"
// WHY: Serves dual duty in this compiler:
//   1) As YYSTYPE (semantic value passed between Flex lexer and Bison parser nodes).
//   2) As entries stored inside ScopeTable hash buckets.
// WITHOUT IT: Neither the parser nor the symbol table would have a unified object to store token names, types, array sizes, or function signatures.
class symbol_info
{
private:
    // [TOPIC: SYMBOL CORE FIELDS]
    // Example: For "int a;", name="a" and type="ID". For "a+b", name="a+b" and type="simp_expr".
    // WHY: name holds the source code text (lexeme or combined rule text); type holds the token/non-terminal label.
    // WITHOUT IT: The symbol table could not identify symbols by name, and logs could not print < a : ID >.
    string name;
    string type;

    // [TOPIC: SYMBOL KIND & DATA TYPE]
    // Example: For "int f[10];", kind="ARRAY", data_type="int", array_size=10.
    //          For "void main()", kind="FUNCTION", data_type="void".
    // WHY: Distinguishes variables, arrays, and functions so info_string() prints the right format in the log.
    // WITHOUT IT: Arrays and functions would look identical to plain variables in the symbol table output.
    // what kind of symbol this is: "VARIABLE", "ARRAY" or "FUNCTION" ("" for plain tokens)
    string kind;
    // data type of a variable/array or the return type of a function (int/float/char/void)
    string data_type;

    // [TOPIC: ARRAY SIZE & FUNCTION ARGUMENTS]
    // Example: For "f[10]" -> array_size=10.
    //          For "func(a, b)" -> argument_list node gets arg_count=2.
    // WHY: array_size records declared length; arg_count lets factor count how many arguments were passed in a call.
    // WITHOUT IT: Array size wouldn't show "Size: 10" in logs, and function calls wouldn't know how many arguments were passed.
    // number of elements, only meaningful when the symbol is an array
    int array_size;
    // number of arguments, only used for the argument-list nodes of the parse tree
    int arg_count;

    // [TOPIC: FUNCTION PARAMETERS]
    // Example: For "int func(int a, float b)", param_types=["int","float"], param_names=["a","b"].
    // WHY: Stores ordered parameter signature using parallel vectors (index i of types matches index i of names).
    // WITHOUT IT: Function entries in the global scope table couldn't display "Number of Parameters: 2" or "Parameter Details: int a, float b".
    // parameter types and names, only meaningful when the symbol is a function
    vector<string> param_types;
    vector<string> param_names;

public:
    // [TOPIC: CONSTRUCTOR INITIALIZATION]
    // Example: new symbol_info("a", "ID") creates a symbol with name="a", type="ID", kind="", data_type="", array_size=0, arg_count=0.
    // WHY: Initializes numeric fields (array_size, arg_count) to 0 so they never hold garbage memory values.
    // WITHOUT IT: Uninitialized ints in C++ contain random stack/heap garbage, causing bogus array sizes or arg counts.
    symbol_info(string name, string type)
    {
        this->name = name;
        this->type = type;
        this->kind = "";
        this->data_type = "";
        this->array_size = 0;
        this->arg_count = 0;
    }

    // [TOPIC: GETTERS & SETTERS]
    // Example: s->get_name() returns "func"; v->set_kind("VARIABLE").
    // WHY: Encapsulation—private members are accessed/updated safely through public methods.
    // WITHOUT IT: External classes (scope_table, parser actions) could not read or modify private attributes.
    string get_name()
    {
        return name;
    }
    string get_type()
    {
        return type;
    }
    void set_name(string name)
    {
        this->name = name;
    }
    void set_type(string type)
    {
        this->type = type;
    }

    string get_kind() { return kind; }
    void set_kind(string k) { kind = k; }

    string get_data_type() { return data_type; }
    void set_data_type(string t) { data_type = t; }

    int get_array_size() { return array_size; }
    void set_array_size(int n) { array_size = n; }

    int get_arg_count() { return arg_count; }
    void set_arg_count(int n) { arg_count = n; }

    // [TOPIC: ADDING FUNCTION PARAMETERS]
    // Example: add_param("float", "b") appends "float" to param_types and "b" to param_names.
    //          For unnamed prototype params like "int func(int)", pname is "".
    // WHY: Keeps parameter types and names synchronized in the order they appear in the declaration.
    // WITHOUT IT: Function definitions couldn't record their parameter list in the symbol table.
    void add_param(string ptype, string pname)
    {
        param_types.push_back(ptype);
        param_names.push_back(pname);
    }
    int get_param_count() { return (int)param_types.size(); }
    vector<string> get_param_types() { return param_types; }
    vector<string> get_param_names() { return param_names; }

    // [TOPIC: SYMBOL FORMATTING FOR LOGS]
    // Example: For f[10], returns:
    //   < f : ID >
    //   Array
    //   Type: int
    //   Size: 10
    // WHY: Centralizes how variables, arrays, and functions are formatted when printing a ScopeTable.
    // WITHOUT IT: scope_table::print_scope_table() would have to duplicate formatting logic for each symbol kind.
    // text used when a symbol is printed inside a scope table
    string info_string()
    {
        string s = "< " + name + " : " + type + " >\n";
        if (kind == "ARRAY")
        {
            s += "Array\nType: " + data_type + "\nSize: " + to_string(array_size) + "\n\n";
        }
        else if (kind == "FUNCTION")
        {
            s += "Function Definition\nReturn Type: " + data_type + "\nNumber of Parameters: " + to_string(param_types.size()) + "\nParameter Details: ";
            for (size_t i = 0; i < param_types.size(); i++)
            {
                if (i) s += ", ";
                s += param_types[i];
                // Only print parameter name if one was provided (unnamed params have "").
                if (param_names[i] != "") s += " " + param_names[i];
            }
            s += "\n";
        }
        else
        {
            // Default branch handles "VARIABLE" (and any plain symbol with kind=="").
            s += "Variable\nType: " + data_type + "\n\n";
        }
        return s;
    }

    // [TOPIC: DESTRUCTOR]
    // Example: Triggered when "delete *it;" runs in ~scope_table() or cleanup in main().
    // WHY: std::string and std::vector automatically free their own internal memory.
    // WITHOUT IT: C++ generates an implicit empty destructor automatically, so keeping it explicit documents ownership.
    ~symbol_info()
    {
        // nothing is allocated dynamically inside this class
    }
};

#endif
