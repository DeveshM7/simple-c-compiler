/*
 * simple.y: parser and x86-64 code generator for the "simple C" language.
 *
 * Parses the token stream from simple.l and emits AT&T-syntax x86-64
 * assembly directly during the reduction of each grammar rule.
 */

%token  <string_val> WORD

%token 	NOTOKEN LPARENT RPARENT LBRACE RBRACE LCURLY RCURLY COMA SEMICOLON EQUAL STRING_CONST LONG LONGSTAR VOID CHARSTAR CHARSTARSTAR INTEGER_CONST AMPERSAND OROR ANDAND EQUALEQUAL NOTEQUAL LESS GREAT LESSEQUAL GREATEQUAL PLUS MINUS TIMES DIVIDE PERCENT IF ELSE WHILE DO FOR CONTINUE BREAK RETURN

%union  {
    char   *string_val;
    int nargs;
    int my_nlabel;
}

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>

bool var_type;

int yylex();
int yyerror(const char * s);

extern int line_number;
const char * input_file;
char * asm_file;
FILE * fasm;

#define MAX_ARGS 5
int nargs;
char * args_table[MAX_ARGS];

#define MAX_GLOBALS 100
int nglobals = 0;
char * global_vars_table[MAX_GLOBALS];
bool global_data_type[MAX_GLOBALS];

#define MAX_LOCALS 32
int nlocals = 0;
char * local_vars_table[MAX_LOCALS];
bool local_data_type[MAX_LOCALS];

#define MAX_STRINGS 100
int nstrings = 0;
char * string_table[MAX_STRINGS];

int nloops = 0;

char *regStk[]={ "rbx", "r10", "r13", "r14", "r15"};
char nregStk = sizeof(regStk)/sizeof(char*);

char *regArgs[]={ "rdi", "rsi", "rdx", "rcx", "r8", "r9"};
char nregArgs = sizeof(regArgs)/sizeof(char*);


int top = 0;

int nargs =0;

int nlabel = 0;


%}

%%

goal:	program
  ;

program :
        function_or_var_list;

function_or_var_list:
        function_or_var_list function
        | function_or_var_list global_var
        | /*empty */
  ;

function:
         var_type WORD
         {
     fprintf(fasm, "\t.text\n");
     fprintf(fasm, ".globl %s\n", $2);
     fprintf(fasm, "%s:\n", $2);

     fprintf(fasm, "\t# Save Frame pointer\n");
     fprintf(fasm, "\tpushq %%rbp\n");
                 fprintf(fasm, "\tmovq %%rsp,%%rbp\n");

     fprintf(fasm, "\tsubq $256, %%rsp\n");

     fprintf(fasm, "# Save registers. \n");
     fprintf(fasm, "# Push one extra to align stack to 16bytes\n");
                 fprintf(fasm, "\tpushq %%rbx\n");
     fprintf(fasm, "\tpushq %%rbx\n");
     fprintf(fasm, "\tpushq %%r10\n");
     fprintf(fasm, "\tpushq %%r13\n");
     fprintf(fasm, "\tpushq %%r14\n");
     fprintf(fasm, "\tpushq %%r15\n");
     top = 0;
     nlocals = 0;

   }
   LPARENT arguments RPARENT compound_statement
         {

     fprintf(fasm, "# Restore registers\n");
     fprintf(fasm, "\tpopq %%r15\n");
     fprintf(fasm, "\tpopq %%r14\n");
     fprintf(fasm, "\tpopq %%r13\n");
     fprintf(fasm, "\tpopq %%r10\n");
     fprintf(fasm, "\tpopq %%rbx\n");
     fprintf(fasm, "\tpopq %%rbx\n");
     fprintf(fasm, "\taddq $256, %%rsp\n");
                 fprintf(fasm, "\tleave\n");
     fprintf(fasm, "\tret\n");
         }
  ;

arg_list:
         arg
         | arg_list COMA arg
   ;

arguments:
         arg_list
   | /*empty*/
   ;

arg: var_type WORD {
        char * id = $<string_val>2;
        local_vars_table[nlocals] = id;
        local_data_type[nlocals] = var_type;
        nlocals++;
        for (int i = 0; i < nlocals; i++) {
           fprintf(fasm, "\tmovq %%%s, -%d(%%rbp)\n", regArgs[i], 8*(i+1));
        }
}
;

global_var:
        var_type global_var_list SEMICOLON;

global_var_list:
        WORD {
                fprintf(fasm, "\t.data\n");
                fprintf(fasm, "\t.comm %s, 8\n", $1);
                global_vars_table[nglobals] = $<string_val>1;
                global_data_type[nglobals] = var_type;
                nglobals++;
        }
        | global_var_list COMA WORD {
                fprintf(fasm, "\t.comm %s, 8\n", $3);
                global_vars_table[nglobals] = $<string_val>3;
                global_data_type[nglobals] = var_type;
                nglobals++;
        }
        ;

var_type:
      CHARSTAR {
            var_type = true;
      }
      | CHARSTARSTAR {
            var_type = false;
      }
      | LONG {
            var_type = false;
      }
      | LONGSTAR {
            var_type = false;
      }
      | VOID {
            var_type = false;
      }
      ;

assignment:
         WORD EQUAL expression {
              int pos = -1;
              char * id = $<string_val>1;
              for (int i = 0; i < nlocals; i++) {
                        if (strcmp(local_vars_table[i], id)==0) {
                            pos = i;
                            break;
                        }
              }
              if (pos == -1) {
                        fprintf(fasm, "\tmovq %%%s, %s\n", regStk[top-1], id);
              }
              else {
                        fprintf(fasm, "\tmovq %%%s, -%d(%%rbp)\n", regStk[top-1], 8*(pos+1));
              }
              top--;
         }
   | WORD LBRACE expression RBRACE EQUAL expression {

            fprintf(fasm, "# Assignment of array\n");
            int pos = -1;
            char * id = $<string_val>1;
            for (int i = 0; i < nlocals; i++) {
                      if (strcmp(local_vars_table[i], id) == 0) {
                            pos = i;
                            break;
                      }
            }
            if (pos == -1) {
                for (int i = 0; i < nglobals; i++) {
                      if (strcmp(global_vars_table[i], id) == 0) {
                            pos = i;
                            break;
                      }
                }
                if (!global_data_type[pos]) {
                      fprintf(fasm, "\tshl $3, %%%s\n", regStk[top-2]);
                }
                fprintf(fasm, "# Global variable array\n");
                fprintf(fasm, "\taddq %s, %%%s\n", id, regStk[top-2]);
            }
            else {
                if (!local_data_type[pos]) {
                      fprintf(fasm, "\tshl $3, %%%s\n", regStk[top-2]);
                }
                fprintf(fasm, "# Local variable array\n");
                fprintf(fasm, "\taddq -%d(%%rbp), %%%s\n", (pos+1)*8, regStk[top-2]);
            }
            fprintf(fasm, "# EQUAL expression assignment\n");
            fprintf(fasm, "\tmovq %%%s, (%%%s)\n", regStk[top-1], regStk[top-2]);
            fprintf(fasm, "# top -= 2\n");
            top = top-2;
   }
   ;

call :
         WORD LPARENT  call_arguments RPARENT {
     char * funcName = $<string_val>1;
     int nargs = $<nargs>3;
     int i;
     fprintf(fasm,"     # func=%s nargs=%d\n", funcName, nargs);
     fprintf(fasm,"     # Move values from reg stack to reg args\n");
     for (i=nargs-1; i>=0; i--) {
      top--;
      fprintf(fasm, "\tmovq %%%s, %%%s\n",
        regStk[top], regArgs[i]);
     }
     if (!strcmp(funcName, "printf")) {
       // printf has a variable number of arguments
       // and it need the following
       fprintf(fasm, "\tmovl    $0, %%eax\n");
     }
     fprintf(fasm, "\tcall %s\n", funcName);
     fprintf(fasm, "\tmovq %%rax, %%%s\n", regStk[top]);
     top++;
         }
      ;

call_arg_list:
         expression {
    $<nargs>$=1;
   }
         | call_arg_list COMA expression {
    $<nargs>$++;
   }

   ;

call_arguments:
         call_arg_list { $<nargs>$=$<nargs>1; }
   | /*empty*/ { $<nargs>$=0;}
   ;

expression :
         logical_or_expr
   ;

logical_or_expr:
         logical_and_expr
   | logical_or_expr OROR logical_and_expr {
         fprintf(fasm, "\torq %%%s, %%%s\n",
                         regStk[top-1], regStk[top-2]);
         top--;
   }
   ;

logical_and_expr:
         equality_expr
   | logical_and_expr ANDAND equality_expr {
         fprintf(fasm, "\tandq %%%s, %%%s\n",
                         regStk[top-1], regStk[top-2]);
         top--;
   }
   ;

equality_expr:
         relational_expr
   | equality_expr EQUALEQUAL relational_expr {
          fprintf(fasm, "\txor %%rax,%%rax\n");
          fprintf(fasm, "\tcmpq %%%s, %%%s\n",
                          regStk[top-1], regStk[top-2]);
          fprintf(fasm, "\tsete %%al\n");
          fprintf(fasm, "\tmovq %%rax, %%%s\n",
                          regStk[top-2]);
          top--;
   }
   | equality_expr NOTEQUAL relational_expr {
          fprintf(fasm, "\txor %%rax,%%rax\n");
          fprintf(fasm, "\tcmpq %%%s, %%%s\n",
                          regStk[top-1], regStk[top-2]);
          fprintf(fasm, "\tsetne %%al\n");
          fprintf(fasm, "\tmovq %%rax, %%%s\n",
                          regStk[top-2]);
          top--;
   }
   ;

relational_expr:
         additive_expr
   | relational_expr LESS additive_expr {
          fprintf(fasm, "\txor %%rax,%%rax\n");
          fprintf(fasm, "\tcmpq %%%s, %%%s\n",
                          regStk[top-1], regStk[top-2]);
          fprintf(fasm, "\tsetl %%al\n");
          fprintf(fasm, "\tmovq %%rax, %%%s\n",
                          regStk[top-2]);
          top--;
   }
   | relational_expr GREAT additive_expr {
          fprintf(fasm, "\txor %%rax,%%rax\n");
          fprintf(fasm, "\tcmpq %%%s, %%%s\n",
                          regStk[top-1], regStk[top-2]);
          fprintf(fasm, "\tsetg %%al\n");
          fprintf(fasm, "\tmovq %%rax, %%%s\n",
                          regStk[top-2]);
          top--;
   }
   | relational_expr LESSEQUAL additive_expr {
          fprintf(fasm, "\txor %%rax,%%rax\n");
          fprintf(fasm, "\tcmpq %%%s, %%%s\n",
                          regStk[top-1], regStk[top-2]);
          fprintf(fasm, "\tsetle %%al\n");
          fprintf(fasm, "\tmovq %%rax, %%%s\n",
                          regStk[top-2]);
          top--;
   }
   | relational_expr GREATEQUAL additive_expr {
          fprintf(fasm, "\txor %%rax,%%rax\n");
          fprintf(fasm, "\tcmpq %%%s, %%%s\n",
                          regStk[top-1], regStk[top-2]);
          fprintf(fasm, "\tsetge %%al\n");
          fprintf(fasm, "\tmovq %%rax, %%%s\n",
                          regStk[top-2]);
          top--;
   }
   ;

additive_expr:
          multiplicative_expr
    | additive_expr PLUS multiplicative_expr {
        fprintf(fasm,"\n\t# +\n");
        if (top<nregStk) {
            fprintf(fasm, "\taddq %%%s,%%%s\n", 
            regStk[top-1], regStk[top-2]);
            top--;
        }
    }
    | additive_expr MINUS multiplicative_expr {
        fprintf(fasm,"\n\t# -\n");
        if (top<nregStk) {
            fprintf(fasm, "\tsubq %%%s, %%%s\n",
            regStk[top-1], regStk[top-2]);
            top--;
        }
    }
    ;

multiplicative_expr:
          primary_expr
    | multiplicative_expr TIMES primary_expr {
        fprintf(fasm,"\n\t# *\n");
        if (top<nregStk) {
            fprintf(fasm, "\timulq %%%s,%%%s\n", 
            regStk[top-1], regStk[top-2]);
            top--;
        }
    }
    | multiplicative_expr DIVIDE primary_expr {
        fprintf(fasm,"\n\t# div \n");
        if (top<nregStk) {
            fprintf(fasm, "\tmovq %%%s, %%rax\n",
            regStk[top-2]);
            fprintf(fasm, "\txor %%rdx, %%rdx\n");
            fprintf(fasm, "\tidivq %%%s\n",
            regStk[top-1]);
            fprintf(fasm, "\tmovq %%rax, %%%s\n",
            regStk[top-2]);
            top--;
        }
    }
    | multiplicative_expr PERCENT primary_expr {
        fprintf(fasm,"\n\t# %%\n");
        if (top<nregStk) {
            fprintf(fasm, "\tmovq %%%s, %%rax\n",
            regStk[top-2]);
            fprintf(fasm, "\txor %%rdx, %%rdx\n");
            fprintf(fasm, "\tidivq %%%s\n",
            regStk[top-1]);
            fprintf(fasm, "\tmovq %%rdx, %%%s\n",
            regStk[top-2]);
            top--;
        }
    }
    ;

primary_expr:
    STRING_CONST {
      // Add string to string table.
      // String table will be produced later
      string_table[nstrings]=$<string_val>1;
      fprintf(fasm, "\t#top=%d\n", top);
      fprintf(fasm, "\n\t# push string %s top=%d\n",
        $<string_val>1, top);
      if (top<nregStk) {
        fprintf(fasm, "\tmovq $string%d, %%%s\n", 
        nstrings, regStk[top]);
        //fprintf(fasm, "\tmovq $%s,%%%s\n", 
        //$<string_val>1, regStk[top]);
        top++;
      }
      nstrings++;
    }
          | call
    | WORD {
      // Assume it is a global variable
      int pos = -1;
      char * id = $<string_val>1;
      for (int i = 0; i < nlocals; i++) {
            if(strcmp(local_vars_table[i], id)==0) {
              pos = i;
              break;
            }
      }
      if (pos == -1) {
      // Global Variable
          fprintf(fasm, "\tmovq %s,%%%s\n", id, regStk[top]);
      }
      else {
          fprintf(fasm, "\tmovq -%d(%%rbp), %%%s\n", 8*(pos+1), regStk[top]);
      }
      top++;
    }
    | WORD LBRACE expression RBRACE {
            fprintf(fasm, "# Primary Exp\n");
            int pos = -1;
            char * id = $<string_val>1;
            bool byte = true;
            for (int i = 0; i < nlocals; i++) {
                  if(strcmp(local_vars_table[i], id) == 0) {
                  pos = i;
                  break;
                  }
            }

            if (pos == -1) {
                for (int i = 0; i < nglobals; i++) {
                      if (strcmp(global_vars_table[i], id) == 0) {
                            pos = i;
                            break;
                      }
                }
                if (!global_data_type[pos]) {
                      fprintf(fasm, "\tshl $3, %%%s\n", regStk[top-1]);
                      byte = false;
                }
                fprintf(fasm, "# Global variable array\n");
                fprintf(fasm, "\taddq %s, %%%s\n", id, regStk[top-1]);
                fprintf(fasm, "\tmovq (%%%s), %%%s\n", regStk[top-1], regStk[top-1]);
            }
            else {
                if (!local_data_type[pos]) {
                      fprintf(fasm, "\tshl $3, %%%s\n", regStk[top-1]);
                      byte = false;
                }
                fprintf(fasm, "# Local variable array\n");
                fprintf(fasm, "\taddq -%d(%%rbp), %%%s\n", (pos+1)*8, regStk[top-1]);
                fprintf(fasm, "\tmovq (%%%s), %%%s\n", regStk[top-1], regStk[top-1]);
            }

            if (byte) {
                fprintf(fasm, "\tandq $0xFF, %%%s\n", regStk[top-1]);
            }
    }
    | AMPERSAND WORD {
          fprintf(fasm, "# Ampersand\n");
          int pos = -1;
          char * id = $<string_val>2;
          for (int i = 0; i < nlocals; i++) {
                if (strcmp(local_vars_table[i], id) == 0) {
                    pos = i;
                    break;
                 }
          }
          if (pos == -1) {
                fprintf(fasm, "\t $%s, %%%s\n", id, regStk[top]);
          }
          else {
                fprintf(fasm, "\tleaq -%d(%%rbp), %%%s\n", 8*(pos+1), regStk[top]);
          }
          top++;
    }
    | INTEGER_CONST {
          fprintf(fasm, "\n\t# push %s\n", $<string_val>1);
          if (top<nregStk) {
                fprintf(fasm, "\tmovq $%s,%%%s\n", 
                $<string_val>1, regStk[top]);
                top++;
          }
          else {
               fprintf(stderr, "Line %d: Register overflow\n", line_number);
               exit(1);
          }
    }
    | LPARENT expression RPARENT
    ;

compound_statement:
   LCURLY statement_list RCURLY
   ;

statement_list:
         statement_list statement
   | /*empty*/
   ;

local_var:
        var_type local_var_list SEMICOLON;

local_var_list: 
        WORD {
              // first local variable
              local_vars_table[nlocals] = $<string_val>1;
              local_data_type[nlocals] = var_type;
              nlocals++;
        }
        | local_var_list COMA WORD {
              // second and after
              local_vars_table[nlocals] = $<string_val>3;
              local_data_type[nlocals] = var_type;
              nlocals++;
        }
        ;

statement:
         assignment SEMICOLON
   | call SEMICOLON { top= 0; /* Reset register stack */ }
   | local_var
   | compound_statement
   | IF LPARENT {
    $<my_nlabel>1 = nlabel;
    nlabel++;
   }
   expression {
    fprintf(fasm, "\tcmpq $0, %%%s\n", regStk[top-1]);
    fprintf(fasm, "\tje else_%d\n", $<my_nlabel>1);
    top--;
   }
   RPARENT statement {
    fprintf(fasm, "\tjmp end_if_%d\n", $<my_nlabel>1);
    fprintf(fasm, "else_%d:\n", $<my_nlabel>1);
   }
   else_optional {
    fprintf(fasm, "end_if_%d:\n", $<my_nlabel>1);
   }
   | WHILE LPARENT {
    $<my_nlabel>1=nlabel;
    nloops = nlabel;
    nlabel++;
    fprintf(fasm, "while_start_%d:\n", $<my_nlabel>1);
    fprintf(fasm, "continue_%d:\n", $<my_nlabel>1);
    }
         expression RPARENT {
    fprintf(fasm, "\tcmpq $0, %%%s\n", regStk[top-1]);
    fprintf(fasm, "\tje while_end_%d\n", $<my_nlabel>1);
    top--;
    }
         statement {
    fprintf(fasm, "\tjmp while_start_%d\n", $<my_nlabel>1);
    fprintf(fasm, "while_end_%d:\n", $<my_nlabel>1);
    fprintf(fasm, "break_%d:\n", $<my_nlabel>1);
    nloops--;
   }
   | DO {
    $<my_nlabel>1 = nlabel;
    nloops = nlabel;
    nlabel++;
    fprintf(fasm, "do_%d:\n", $<my_nlabel>1);
    fprintf(fasm, "continue_%d:\n", $<my_nlabel>1);
   }
   statement {
   }
   WHILE LPARENT expression {
    fprintf(fasm, "\tcmpq $0, %%%s\n", regStk[top-1]);
    fprintf(fasm, "\tjne do_%d\n", $<my_nlabel>1);
    fprintf(fasm, "break_%d:\n", $<my_nlabel>1);
    nloops--;
   }
   RPARENT SEMICOLON
   | FOR LPARENT assignment SEMICOLON {
    $<my_nlabel>1 = nlabel;
    nloops = nlabel;
    nlabel++;
    fprintf(fasm, "for_start_%d:\n", $<my_nlabel>1);
   }
   expression {
    fprintf(fasm, "\tcmpq $0, %%%s\n", regStk[top-1]);
    fprintf(fasm, "\tje for_end_%d\n", $<my_nlabel>1);
    top--;
   }
   SEMICOLON {
    fprintf(fasm, "\tjmp for_body_%d\n", $<my_nlabel>1);
    fprintf(fasm, "for_increment_%d:\n", $<my_nlabel>1);
    fprintf(fasm, "continue_%d:\n", $<my_nlabel>1);
   }
   assignment {
    fprintf(fasm, "\tjmp for_start_%d\n", $<my_nlabel>1);
   }
   RPARENT {
    fprintf(fasm, "for_body_%d:\n", $<my_nlabel>1);
   }
   statement {
    fprintf(fasm, "\tjmp for_increment_%d\n", $<my_nlabel>1);
    fprintf(fasm, "for_end_%d:\n", $<my_nlabel>1);
    fprintf(fasm, "break_%d:\n", $<my_nlabel>1);
    nloops--;
   }
   | jump_statement
   ;

else_optional:
         ELSE  statement
   | /* empty */
         ;

jump_statement:
     CONTINUE SEMICOLON {
            fprintf(fasm, "\tjmp continue_%d\n", nloops);
   }
   | BREAK SEMICOLON {
            fprintf(fasm, "\tjmp break_%d\n", nloops);
   }
   | RETURN expression SEMICOLON {
     fprintf(fasm, "\tmovq %%%s, %%rax\n", regStk[top-1]);
     top--;
     fprintf(fasm, "# Restore registers\n");
     fprintf(fasm, "\tpopq %%r15\n");
     fprintf(fasm, "\tpopq %%r14\n");
     fprintf(fasm, "\tpopq %%r13\n");
     fprintf(fasm, "\tpopq %%r10\n");
     fprintf(fasm, "\tpopq %%rbx\n");
     fprintf(fasm, "\tpopq %%rbx\n");
     fprintf(fasm, "\taddq $256, %%rsp\n");
                 fprintf(fasm, "\tleave\n");
     fprintf(fasm, "\tret\n");
   }
   ;

%%

void yyset_in (FILE *  in_str );

int
yyerror(const char * s)
{
  fprintf(stderr,"%s:%d: %s\n", input_file, line_number, s);
  return 0;
}


int
main(int argc, char **argv)
{
  // Make sure there are enough arguments
  if (argc <2) {
    fprintf(stderr, "Usage: simple file\n");
    exit(1);
  }

  // Get file name
  input_file = strdup(argv[1]);

  int len = strlen(input_file);
  if (len < 2 || input_file[len-2]!='.' || input_file[len-1]!='c') {
    fprintf(stderr, "Error: file extension is not .c\n");
    exit(1);
  }

  // Get assembly file name
  asm_file = strdup(input_file);
  asm_file[len-1]='s';

  // Open file to compile
  FILE * f = fopen(input_file, "r");
  if (f==NULL) {
    fprintf(stderr, "Cannot open file %s\n", input_file);
    perror("fopen");
    exit(1);
  }

  // Create assembly file
  fasm = fopen(asm_file, "w");
  if (fasm==NULL) {
    fprintf(stderr, "Cannot open file %s\n", asm_file);
    perror("fopen");
    exit(1);
  }

  // Uncomment for debugging
  //fasm = stderr;

  // Create compilation file
  //
  yyset_in(f);
  yyparse();

  // Generate string table
  int i;
  for (i = 0; i<nstrings; i++) {
    fprintf(fasm, "string%d:\n", i);
    fprintf(fasm, "\t.string %s\n\n", string_table[i]);
  }

  fclose(f);
  fclose(fasm);

  return 0;
}
