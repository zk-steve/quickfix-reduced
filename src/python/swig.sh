#!/bin/sh

swig -I../C++ -threads -D__cpp_noexcept_function_type -python -c++ -o QuickfixPython.cpp quickfix.i
cat quickfix_fields.py >> quickfix.py
sed -i.bak "s/object.__getattr__/object.__getattribute__/g" quickfix.py
rm -f quickfix.py.bak
