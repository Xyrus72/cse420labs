// [TOPIC: INCLUDE GUARDS]
// Example: Prevents symbol_table from being defined more than once if included by multiple files.
// WHY: Avoids C++ redefinition errors.
// WITHOUT IT: Fails compilation on multiple inclusions.
#ifndef SYMBOL_TABLE_H
#define SYMBOL_TABLE_H

#include "scope_table.h"

// [TOPIC: EXTERN LOG STREAM]
// Example: outlog is created in 22201643.y and opened as "22201643_log.txt" in main().
// WHY: `extern` tells the compiler "outlog exists in another .cpp/.c file; link to it" so enter_scope/exit_scope can log directly.
// WITHOUT IT: symbol_table.h would either fail to compile (`outlog` undeclared) or create a second conflicting global stream.
// the log file is defined in the parser file
extern ofstream outlog;

// [TOPIC: SYMBOL TABLE (STACK OF SCOPES)]
// Example: During main() in input.c:
//   current_scope -> [ScopeTable #3 (main locals)] -> parent -> [ScopeTable #1 (Global: func, main)] -> NULL
// WHY: Implements lexical scoping as a linked stack of scope_tables: inner scopes point outward to parent scopes.
// WITHOUT IT: The compiler could only manage one global scope and couldn't track entering/exiting function or block scopes.
class symbol_table
{
private:
    scope_table *current_scope;
    int bucket_count;
    int current_scope_id;

public:
    symbol_table(int bucket_count);
    ~symbol_table();
    void enter_scope();
    void exit_scope();
    bool insert(symbol_info* symbol);
    bool remove(symbol_info* symbol);
    symbol_info* lookup(symbol_info* symbol);
    void print_current_scope();
    void print_all_scopes(ofstream& outlog);
};

// [TOPIC: SYMBOL TABLE CONSTRUCTOR]
// Example: In main(): table = new symbol_table(10); sets bucket_count=10, current_scope=NULL, current_scope_id=0.
// WHY: Prepares an empty scope stack before enter_scope() creates ScopeTable #1 (Global).
// WITHOUT IT: current_scope_id and current_scope would be uninitialized garbage.
symbol_table::symbol_table(int bucket_count)
{
    this->bucket_count = bucket_count;
    this->current_scope = NULL;
    this->current_scope_id = 0;
}

// [TOPIC: SYMBOL TABLE DESTRUCTOR]
// Example: At the end of main(), `delete table;` destroys ScopeTable #1 (Global) and frees "func" and "main".
// WHY: Walks any remaining scopes still on the stack and deletes them cleanly.
// WITHOUT IT: Global ScopeTable #1 would leak when the program exits.
symbol_table::~symbol_table()
{
    while (current_scope != NULL)
    {
        scope_table *parent = current_scope->get_parent_scope();
        delete current_scope;
        current_scope = parent;
    }
}

// [TOPIC: ENTER SCOPE (PUSH)]
// Example:
//   - At program start: current_scope_id becomes 1 -> Global ScopeTable #1
//   - Entering func():  current_scope_id becomes 2 -> ScopeTable #2 (parent = #1)
//   - Entering main():  current_scope_id becomes 3 (even though #2 exited!) -> ScopeTable #3 (parent = #1)
// WHY: Pushes a new scope_table onto the stack whenever we start the program or see '{', linking it to the previous current_scope.
// WITHOUT IT: Entering a function or block wouldn't isolate its local variables from the outer scope.
void symbol_table::enter_scope()
{
    current_scope_id++;
    current_scope = new scope_table(bucket_count, current_scope_id, current_scope);
    outlog << "New ScopeTable with ID " << current_scope_id << " created" << endl << endl;
}

// [TOPIC: EXIT SCOPE (POP)]
// Example: At '}' of func() on line 3, logs "Scopetable with ID 2 removed", deletes #2, and sets current_scope back to #1.
// WHY: Pops the innermost scope when a block ends, freeing local symbols while keeping outer scopes intact.
//      The `current_scope == NULL` guard prevents null-pointer crashes if exit_scope() is ever called on an empty stack.
// WITHOUT IT: Local variables from func() would remain active inside main(), and exiting an empty table would crash.
void symbol_table::exit_scope()
{
    if (current_scope == NULL) return;
    scope_table *parent = current_scope->get_parent_scope();
    outlog << "Scopetable with ID " << current_scope->get_unique_id() << " removed" << endl << endl;
    delete current_scope;
    current_scope = parent;
}

// [TOPIC: INSERT INTO CURRENT SCOPE]
// Example: Inside main(), `int a;` inserts `a` into ScopeTable #3 even though ScopeTable #2 previously had an `a` (and even if Global #1 had an `a`).
// WHY: Declarations always belong to the innermost active scope ONLY, enabling variable shadowing.
// WITHOUT IT: You couldn't declare local variable `a` if a global variable `a` already existed.
// inserts into the current (topmost) scope only
bool symbol_table::insert(symbol_info* symbol)
{
    if (current_scope == NULL) return false;
    return current_scope->insert_in_scope(symbol);
}

// [TOPIC: REMOVE FROM CURRENT SCOPE]
// Example: Deletes a symbol from current_scope only (never deletes from parent scopes).
// WHY: Inner blocks should not accidentally delete outer-scope symbols.
// WITHOUT IT: Removing a shadowed local name could mistakenly delete a global variable.
// removes from the current scope only
bool symbol_table::remove(symbol_info* symbol)
{
    if (current_scope == NULL) return false;
    return current_scope->delete_from_scope(symbol);
}

// [TOPIC: CHAINED SCOPE LOOKUP]
// Example: Looking up `a` inside main() checks ScopeTable #3 first (finds int a) and stops.
//          Looking up `func` inside main() checks #3 (not found), walks parent -> #1 (finds func!).
// WHY: Implements lexical scoping / shadowing: innermost match wins; if absent locally, searches enclosing parent scopes.
// WITHOUT IT: Code inside a function could never see global functions or global variables!
// searches the current scope first, then its parents
symbol_info* symbol_table::lookup(symbol_info* symbol)
{
    for (scope_table *s = current_scope; s != NULL; s = s->get_parent_scope())
    {
        symbol_info *found = s->lookup_in_scope(symbol);
        if (found != NULL) return found;
    }
    return NULL;
}

// [TOPIC: PRINT CURRENT / ALL SCOPES]
// Example: Before exiting main() at line 13, print_all_scopes() prints ScopeTable #3 (locals), then ScopeTable #1 (globals).
// WHY: Lets us inspect the full nested scope chain at the end of every compound_statement and at program end.
// WITHOUT IT: The log file would not show the active Symbol Table snapshots required for Lab 2 grading.
void symbol_table::print_current_scope()
{
    if (current_scope != NULL) current_scope->print_scope_table(outlog);
}

void symbol_table::print_all_scopes(ofstream& outlog)
{
    outlog << "################################" << endl << endl;
    scope_table *temp = current_scope;
    while (temp != NULL)
    {
        temp->print_scope_table(outlog);
        temp = temp->get_parent_scope();
    }
    outlog << "################################" << endl << endl;
}

#endif
