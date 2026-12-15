# Where these files come from

## sources.csv: CMaNGOS Classic-DB

Made from https://github.com/cmangos/classic-db, by the CMaNGOS and Classic-DB contributors (earlier the MaNGOS Foundation and Zero Project teams). They release it under the GNU General Public License, version 3: the same licence as ItemPlanner (`LICENSE` at the top of this repo).

- File: `Full_DB/ClassicDB_1_12_1_z2815.sql.gz`, at commit 199a4bb1c365c06c4e5d925b52ad6f3ffd4530be, downloaded 2026-12-14.
- Changed: `php build.php import-cmangos` keeps only the IDs of the creatures, chests, containers, vendors and quests that give each item that can be worn or held, and each item a quest asks for or starts from, and marks world drops. Nothing else from the dump is here.

Classic-DB says this of the game's own content: "World of Warcraft content and materials are trademarks and copyrights of Blizzard or its licensors. All rights reserved." It is not affiliated with Blizzard, and neither is ItemPlanner.

## more.csv: pfQuest

Seven items CMaNGOS has no source for, written by hand from the database of pfQuest, https://github.com/shagu/pfQuest, at commit 104f35678ca39ab1fb78b655f815cc7016f5e0c8. Its licence:

MIT License

Copyright (c) 2017-2021 Eric Mauser (Shagu)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
