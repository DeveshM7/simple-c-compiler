#
# scc - a simple C compiler targeting x86-64 assembly
#
LEX=flex
YACC=bison -y
CC=gcc
CFLAGS=-g

all: scc

scc: simple.l simple.y
	$(YACC) -d simple.y
	$(LEX) simple.l
	$(CC) $(CFLAGS) -o scc lex.yy.c y.tab.c
	@echo "Built scc. To run the test suite: cd tests && ./testall"

clean:
	rm -f scc lex.yy.c y.tab.c y.tab.h
	rm -f tests/*.s tests/*.scc tests/*.gcc tests/*.out tests/*.out.* tests/*.gcc.* tests/total.txt
