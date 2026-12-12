n=open("test/new_deploy.hex").read().strip()[2:]; o=open("test/orig_deploy.hex").read().strip()[2:]
open("test/bis/Codes.sol","w").write('// SPDX-License-Identifier: MIT\npragma solidity ^0.8.28;\nlibrary Codes {\n bytes internal constant NEW = hex"%s";\n bytes internal constant ORIG = hex"%s";\n}\n'%(n,o))
