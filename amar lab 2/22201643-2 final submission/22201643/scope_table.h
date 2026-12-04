// [TOPIC: INCLUDE GUARDS]
// Example: Ensures scope_table is defined once even if included from multiple headers.
// WHY: Prevents duplicate class definition errors.
// WITHOUT IT: Multiple inclusions cause compilation failure.
#ifndef SCOPE_TABLE_H
#define SCOPE_TABLE_H

#include "symbol_info.h"

// [TOPIC: SCOPE TABLE (HASH TABLE WITH CHAINING)]
// Example: In input.c, there are 3 scopes created:
//   - ScopeTable #1 (Global): holds "func" (bucket 8) and "main" (bucket 1)
//   - ScopeTable #2 (func body): holds "a" (bucket 7) and "b" (bucket 8)
//   - ScopeTable #3 (main body): holds "d"(0), "e"(1), "f"(2), "g"(3), "i"(5), "a"(7), "b"(8), "c"(9)
// WHY: Each curly-brace block { ... } or global level needs its own isolated hash table so local variables don't clash with other functions.
// WITHOUT IT: All variables from every function would mix into one flat table, making local scoping and variable shadowing impossible.
class scope_table
{
private:
    // [TOPIC: SCOPE TABLE DATA MEMBERS]
    // Example: bucket_count=10, unique_id=2 (for func), parent_scope -> ScopeTable #1 (Global).
    // WHY:
    //   - bucket_count: number of slots in the hash array.
    //   - unique_id: sequential ID printed in ScopeTable # <id>.
    //   - parent_scope: pointer to enclosing outer scope (NULL for Global Scope #1).
    //   - table: vector of doubly-linked lists (separate chaining handles hash collisions).
    // WITHOUT IT: No way to store symbols in O(1) average time or link inner scopes to outer scopes.
    int bucket_count;
    int unique_id;
    scope_table *parent_scope = NULL;
    vector<list<symbol_info *>> table;

    // [TOPIC: HASH FUNCTION]
    // Example: For "func": 'f'(102) + 'u'(117) + 'n'(110) + 'c'(99) = 428; 428 % 10 = bucket 8!
    //          For "a": 'a'(97) % 10 = bucket 7!
    // WHY: Maps any identifier string deterministically to a valid bucket index in [0, bucket_count - 1].
    //      Casting to (unsigned char) ensures extended ASCII bytes never become negative numbers.
    // WITHOUT IT: Negative or out-of-bounds indices would crash vector::operator[] with memory corruption.
    int hash_function(string name)
    {
        // sum of the ASCII codes of the name, reduced to the range [0, bucket_count)
        unsigned long hash = 0;
        for (size_t i = 0; i < name.size(); i++)
        {
            hash += (unsigned char)name[i];
        }
        return (int)(hash % bucket_count);
    }

public:
    scope_table();
    scope_table(int bucket_count, int unique_id, scope_table *parent_scope);
    scope_table *get_parent_scope();
    int get_unique_id();
    symbol_info *lookup_in_scope(symbol_info* symbol);
    bool insert_in_scope(symbol_info* symbol);
    bool delete_from_scope(symbol_info* symbol);
    void print_scope_table(ofstream& outlog);
    ~scope_table();
};

// [TOPIC: DEFAULT & PARAMETERIZED CONSTRUCTORS]
// Example: new scope_table(10, 2, global_scope) creates ScopeTable #2 with 10 empty buckets pointing back to global_scope.
// WHY: table.resize(bucket_count) allocates the empty lists upfront so table[idx] is immediately safe to access.
// WITHOUT IT: table would have size 0, and indexing table[idx] would immediately segfault.
scope_table::scope_table()
{
    bucket_count = 10;
    unique_id = 0;
    parent_scope = NULL;
    table.resize(bucket_count);
}

scope_table::scope_table(int bucket_count, int unique_id, scope_table *parent_scope)
{
    this->bucket_count = bucket_count;
    this->unique_id = unique_id;
    this->parent_scope = parent_scope;
    table.resize(bucket_count);
}

scope_table *scope_table::get_parent_scope()
{
    return parent_scope;
}

int scope_table::get_unique_id()
{
    return unique_id;
}

// [TOPIC: LOOKUP IN SINGLE SCOPE]
// Example: Looking up "a" hashes to bucket 7 and iterates only through list at table[7].
// WHY: Checks whether a symbol exists in THIS specific scope (used both by insert_in_scope to detect duplicates and by symbol_table::lookup).
// WITHOUT IT: We couldn't find variables or detect "Multiple declaration of a" in the same scope.
// searches this scope only, symbols are compared by name
symbol_info *scope_table::lookup_in_scope(symbol_info* symbol)
{
    int idx = hash_function(symbol->get_name());
    for (list<symbol_info *>::iterator it = table[idx].begin(); it != table[idx].end(); ++it)
    {
        if ((*it)->get_name() == symbol->get_name()) return *it;
    }
    return NULL;
}

// [TOPIC: INSERT WITH DUPLICATE CHECK]
// Example: If input.c had "int a; float a;" in main(), the second insert finds "a" in ScopeTable #3 and returns false.
// WHY: Enforces single-declaration-per-scope rule; appends new symbols to the bucket's linked list on collision.
// WITHOUT IT: Re-declaring the same variable in the same scope would silently create duplicate entries instead of an error.
// false if a symbol with the same name already exists in this scope
bool scope_table::insert_in_scope(symbol_info* symbol)
{
    if (lookup_in_scope(symbol) != NULL) return false;
    table[hash_function(symbol->get_name())].push_back(symbol);
    return true;
}

// [TOPIC: DELETE FROM SCOPE]
// Example: Removing a symbol frees its heap object (delete *it) and unlinks the node from table[idx].
// WHY: Allows removing entries cleanly without memory leaks.
// WITHOUT IT: Deleted symbol_info objects would remain leaked on the heap or leave dangling pointers in the bucket list.
bool scope_table::delete_from_scope(symbol_info* symbol)
{
    int idx = hash_function(symbol->get_name());
    for (list<symbol_info *>::iterator it = table[idx].begin(); it != table[idx].end(); ++it)
    {
        if ((*it)->get_name() == symbol->get_name())
        {
            delete *it;
            table[idx].erase(it);
            return true;
        }
    }
    return false;
}

// [TOPIC: PRINTING A SCOPE TABLE]
// Example: In ScopeTable #2, buckets 0..6 and 9 are empty (skipped), so only "7 --> < a : ID >" and "8 --> < b : ID >" print.
// WHY: Skips empty buckets (`if (table[i].empty()) continue;`) to keep 22201643_log.txt clean and readable.
// WITHOUT IT: Empty buckets would clutter the log or nothing would appear for the scope contents.
void scope_table::print_scope_table(ofstream& outlog)
{
    outlog << "ScopeTable # "+ to_string(unique_id) << endl;

    for (int i = 0; i < bucket_count; i++)
    {
        if (table[i].empty()) continue;
        outlog << i << " --> " << endl;
        for (list<symbol_info *>::iterator it = table[i].begin(); it != table[i].end(); ++it)
        {
            outlog << (*it)->info_string();
        }
    }
    outlog << endl;
}

// [TOPIC: SCOPE TABLE MEMORY CLEANUP]
// Example: When func() ends at line 3 of input.c, exit_scope() deletes ScopeTable #2, which frees "a" and "b".
// WHY: Every symbol_info* stored in the scope table was allocated with `new`; the scope owns and deletes them here.
// WITHOUT IT: Exiting scopes would leak every local variable's symbol_info memory until the program terminates.
scope_table::~scope_table()
{
    for (int i = 0; i < bucket_count; i++)
    {
        for (list<symbol_info *>::iterator it = table[i].begin(); it != table[i].end(); ++it)
        {
            delete *it;
        }
        table[i].clear();
    }
}

#endif
