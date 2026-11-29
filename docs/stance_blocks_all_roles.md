# Stance blocks, all roles (75 overall at every slot, KC, 2026-11-27)

Tool: tools/stance_blocks.gd. Per role: the 5-game blocks (as asked) then 40-game blocks (noise check). Same opponents and seeds in every block.

## LT

### 5 games per block
```

OL LT as Wanya Morris OL (OL_T): overall 68.5 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 2-3, points 110 for / 102 against)
  GAME RATING (his grade): mean 76.4  (+-3.6)  per game [70, 66, 79, 79, 87]
    run             mean 79.7
    pass            mean 75.4
  average energy 83.5, lowest 35
  Snaps played                                   306
  Pressures allowed                              9   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          5.4% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  3.0
  Pass-block wins                                157/166  (95%)
  Run-block wins                                 104/140  (74%)
  Pancake blocks                                 41.0
  Holding penalties                              1.0
  Team rushing while on field                    135-618 (4.6 ypc)
  Team sacks taken while on field                9.0
  Offense momentum from your play                net +53.7  (peak +11.3, low -7.5)
  Average stamina                                83%
  Lowest stamina                                 35%
  choices used: cut 107, reach 33, kick 131, anchor 35

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 2-3, points 101 for / 106 against)
  GAME RATING (his grade): mean 70.3  (+-7.2)  per game [65, 80, 45, 79, 84]
    run             mean 78.8
    pass            mean 66.2
  average energy 83.7, lowest 44
  Snaps played                                   294
  Pressures allowed                              12   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          7.7% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  3.0
  Pass-block wins                                143/155  (92%)
  Run-block wins                                 103/139  (74%)
  Pancake blocks                                 38.0
  Holding penalties                              1.0
  Team rushing while on field                    134-584 (4.4 ypc)
  Team sacks taken while on field                7.0
  Offense momentum from your play                net +47.9  (peak +10.7, low -6.7)
  Average stamina                                84%
  Lowest stamina                                 44%
  choices used: reach 139, kick 155

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 2-3, points 143 for / 99 against)
  GAME RATING (his grade): mean 77.8  (+-2.0)  per game [70, 80, 82, 79, 78]
    run             mean 81.7
    pass            mean 77.0
  average energy 78.9, lowest 41
  Snaps played                                   310
  Pressures allowed                              8   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          4.9% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  3.0
  Pass-block wins                                154/162  (95%)
  Run-block wins                                 112/148  (76%)
  Pancake blocks                                 50.0
  Holding penalties                              2.0
  Team rushing while on field                    142-716 (5.0 ypc)
  Team sacks taken while on field                7.0
  Offense momentum from your play                net +56.4  (peak +11.0, low -8.2)
  Average stamina                                79%
  Lowest stamina                                 41%
  choices used: cut 148, punch 162

================================================================================================
BLOCK: BALANCED  (5 games: 2-3, points 115 for / 119 against)
  GAME RATING (his grade): mean 73.0  (+-7.0)  per game [87, 81, 48, 68, 81]
    run             mean 73.7
    pass            mean 74.0
  average energy 84.4, lowest 57
  Snaps played                                   301
  Pressures allowed                              9   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          5.5% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  2.0
  Pass-block wins                                154/163  (94%)
  Run-block wins                                 94/138  (68%)
  Pancake blocks                                 40.0
  Holding penalties                              1.0
  Team rushing while on field                    136-546 (4.0 ypc)
  Team sacks taken while on field                5.0
  Offense momentum from your play                net +46.4  (peak +10.4, low -5.1)
  Average stamina                                84%
  Lowest stamina                                 57%
  choices used: drive 138, balanced 163

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 76.4 +-3.6              70.3 +-7.2              77.8 +-2.0              73.0 +-7.0              
  run grade (per game mean)                   79.7 +-5.2              78.8 +-3.0              81.7 +-3.8              73.7 +-3.7              
  pass grade (per game mean)                  75.4 +-3.7              66.2 +-11.2             77.0 +-3.4              74.0 +-12.4             
  rating vs coach (paired)                    -                       -6.0 +-7.9              +1.4 +-3.6              -3.4 +-8.9              
  team points against (total)                 102                     106                     99                      119                     
  Snaps played                                306                     294                     310                     301                     
  Pressures allowed                           9   (NFL: best 1-2 a ga 12   (NFL: best 1-2 a g 8   (NFL: best 1-2 a ga 9   (NFL: best 1-2 a ga 
  Pressure rate allowed                       5.4% of pass-block snap 7.7% of pass-block snap 4.9% of pass-block snap 5.5% of pass-block snap 
  Sacks allowed                               3.0                     3.0                     3.0                     2.0                     
  Pass-block wins                             157/166  (95%)          143/155  (92%)          154/162  (95%)          154/163  (94%)          
  Run-block wins                              104/140  (74%)          103/139  (74%)          112/148  (76%)          94/138  (68%)           
  Pancake blocks                              41.0                    38.0                    50.0                    40.0                    
  Holding penalties                           1.0                     1.0                     2.0                     1.0                     
  Team rushing while on field                 135-618 (4.6 ypc)       134-584 (4.4 ypc)       142-716 (5.0 ypc)       136-546 (4.0 ypc)       
  Team sacks taken while on field             9.0                     7.0                     7.0                     5.0                     
  Offense momentum from your play             net +53.7  (peak +11.3, net +47.9  (peak +10.7, net +56.4  (peak +11.0, net +46.4  (peak +10.4, 
  Average stamina                             83%                     84%                     79%                     84%                     
  Lowest stamina                              35%                     44%                     41%                     57%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 68.7 +-2.0              63.8 +-2.2              69.3 +-1.7              63.9 +-2.0              
  run grade (per game mean)                   73.9 +-1.5              63.9 +-1.7              72.4 +-1.5              65.3 +-1.7              
  pass grade (per game mean)                  67.3 +-2.7              64.6 +-3.1              70.1 +-2.3              64.8 +-2.8              
  rating vs coach (paired)                    -                       -4.9 +-1.9              +0.6 +-1.7              -4.7 +-1.8              
  team points against (total)                 786                     733                     740                     771                     
  Snaps played                                2572                    2582                    2514                    2542                    
  Pressures allowed                           117   (NFL: best 1-2 a  128   (NFL: best 1-2 a  101   (NFL: best 1-2 a  127   (NFL: best 1-2 a  
  Pressure rate allowed                       7.6% of pass-block snap 8.3% of pass-block snap 6.9% of pass-block snap 8.4% of pass-block snap 
  Sacks allowed                               25.0                    21.0                    28.0                    23.0                    
  Pass-block wins                             1413/1530  (92%)        1410/1538  (92%)        1366/1467  (93%)        1392/1519  (92%)        
  Run-block wins                              727/1042  (70%)         620/1043  (59%)         713/1047  (68%)         624/1022  (61%)         
  Pancake blocks                              264.0                   220.0                   249.0                   215.0                   
  Holding penalties                           10.0                    6.0                     14.0                    7.0                     
  Team rushing while on field                 1016-5069 (5.0 ypc)     1011-4835 (4.8 ypc)     1013-4856 (4.8 ypc)     998-4841 (4.9 ypc)      
  Team sacks taken while on field             75.0                    70.0                    78.0                    83.0                    
  Offense momentum from your play             net +392.8  (peak +74.9 net +299.7  (peak +70.9 net +356.9  (peak +76.4 net +291.5  (peak +67.1 
  Average stamina                             83%                     82%                     81%                     82%                     
  Lowest stamina                              39%                     32%                     38%                     38%                     
```

## C

### 5 games per block
```

OL C as Creed Humphrey OL (OL_C): overall 91.1 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 4-1, points 102 for / 83 against)
  GAME RATING (his grade): mean 75.0  (+-4.0)  per game [63, 79, 81, 68, 84]
    run             mean 69.0
    pass            mean 83.6
  average energy 84.0, lowest 46
  Snaps played                                   328
  Pressures allowed                              6   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          3.6% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  1.0
  Pass-block wins                                160/166  (96%)
  Run-block wins                                 100/153  (65%)
  Pancake blocks                                 35.0
  Holding penalties                              3.0
  Team rushing while on field                    139-571 (4.1 ypc)
  Team sacks taken while on field                13.0
  Protection calls: best call chosen             163 of 183 pass snaps
  Offense momentum from your play                net +38.1  (peak +8.6, low -9.3)
  Average stamina                                84%
  Lowest stamina                                 46%
  choices used: cut 123, reach 39, kick 166

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 1-4, points 99 for / 130 against)
  GAME RATING (his grade): mean 73.1  (+-3.4)  per game [60, 77, 74, 75, 79]
    run             mean 56.9
    pass            mean 88.7
  average energy 83.6, lowest 39
  Snaps played                                   297
  Pressures allowed                              3   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          2.0% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  1.0
  Pass-block wins                                146/149  (98%)
  Run-block wins                                 73/138  (53%)
  Pancake blocks                                 25.0
  Holding penalties                              2.0
  Team rushing while on field                    119-524 (4.4 ypc)
  Team sacks taken while on field                9.0
  Protection calls: best call chosen             83 of 170 pass snaps
  Offense momentum from your play                net +25.2  (peak +9.1, low -9.9)
  Average stamina                                84%
  Lowest stamina                                 39%
  choices used: reach 148, kick 149

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 3-2, points 115 for / 110 against)
  GAME RATING (his grade): mean 76.9  (+-2.3)  per game [79, 79, 78, 68, 81]
    run             mean 69.4
    pass            mean 84.7
  average energy 83.1, lowest 38
  Snaps played                                   313
  Pressures allowed                              5   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          3.1% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  1.0
  Pass-block wins                                154/159  (97%)
  Run-block wins                                 94/146  (64%)
  Pancake blocks                                 41.0
  Holding penalties                              2.0
  Team rushing while on field                    126-549 (4.4 ypc)
  Team sacks taken while on field                9.0
  Protection calls: best call chosen             81 of 178 pass snaps
  Offense momentum from your play                net +44.5  (peak +8.8, low -7.9)
  Average stamina                                83%
  Lowest stamina                                 38%
  choices used: cut 154, punch 159

================================================================================================
BLOCK: BALANCED  (5 games: 1-4, points 99 for / 130 against)
  GAME RATING (his grade): mean 72.4  (+-2.8)  per game [62, 78, 76, 75, 72]
    run             mean 57.9
    pass            mean 86.6
  average energy 83.6, lowest 39
  Snaps played                                   299
  Pressures allowed                              4   (NFL: best 1-2 a game, typical 2-3)
  Pressure rate allowed                          2.6% of pass-block snaps  (NFL: best 4-6%, typical 8-9%)
  Sacks allowed                                  1.0
  Pass-block wins                                147/151  (97%)
  Run-block wins                                 75/139  (54%)
  Pancake blocks                                 26.0
  Holding penalties                              2.0
  Team rushing while on field                    120-540 (4.5 ypc)
  Team sacks taken while on field                9.0
  Protection calls: best call chosen             86 of 171 pass snaps
  Offense momentum from your play                net +26.3  (peak +8.8, low -9.9)
  Average stamina                                84%
  Lowest stamina                                 39%
  choices used: drive 148, balanced 151

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 75.0 +-4.0              73.1 +-3.4              76.9 +-2.3              72.4 +-2.8              
  run grade (per game mean)                   69.0 +-8.3              56.9 +-6.2              69.4 +-4.4              57.9 +-5.8              
  pass grade (per game mean)                  83.6 +-3.7              88.7 +-2.8              84.7 +-7.0              86.6 +-1.8              
  rating vs coach (paired)                    -                       -1.9 +-2.4              +1.8 +-3.6              -2.6 +-3.1              
  team points against (total)                 83                      130                     110                     130                     
  Snaps played                                328                     297                     313                     299                     
  Pressures allowed                           6   (NFL: best 1-2 a ga 3   (NFL: best 1-2 a ga 5   (NFL: best 1-2 a ga 4   (NFL: best 1-2 a ga 
  Pressure rate allowed                       3.6% of pass-block snap 2.0% of pass-block snap 3.1% of pass-block snap 2.6% of pass-block snap 
  Sacks allowed                               1.0                     1.0                     1.0                     1.0                     
  Pass-block wins                             160/166  (96%)          146/149  (98%)          154/159  (97%)          147/151  (97%)          
  Run-block wins                              100/153  (65%)          73/138  (53%)           94/146  (64%)           75/139  (54%)           
  Pancake blocks                              35.0                    25.0                    41.0                    26.0                    
  Holding penalties                           3.0                     2.0                     2.0                     2.0                     
  Team rushing while on field                 139-571 (4.1 ypc)       119-524 (4.4 ypc)       126-549 (4.4 ypc)       120-540 (4.5 ypc)       
  Team sacks taken while on field             13.0                    9.0                     9.0                     9.0                     
  Protection calls: best call chosen          163 of 183 pass snaps   83 of 170 pass snaps    81 of 178 pass snaps    86 of 171 pass snaps    
  Offense momentum from your play             net +38.1  (peak +8.6,  net +25.2  (peak +9.1,  net +44.5  (peak +8.8,  net +26.3  (peak +8.8,  
  Average stamina                             84%                     84%                     83%                     84%                     
  Lowest stamina                              46%                     39%                     38%                     39%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 76.3 +-1.5              71.1 +-1.8              74.0 +-1.7              71.0 +-1.7              
  run grade (per game mean)                   67.5 +-1.5              58.6 +-1.8              65.2 +-1.6              59.7 +-1.8              
  pass grade (per game mean)                  84.4 +-2.0              80.4 +-2.2              82.2 +-2.1              79.6 +-2.0              
  rating vs coach (paired)                    -                       -5.2 +-1.6              -2.3 +-1.8              -5.3 +-1.6              
  team points against (total)                 699                     716                     784                     797                     
  Snaps played                                2605                    2587                    2534                    2590                    
  Pressures allowed                           44   (NFL: best 1-2 a g 61   (NFL: best 1-2 a g 52   (NFL: best 1-2 a g 65   (NFL: best 1-2 a g 
  Pressure rate allowed                       3.2% of pass-block snap 4.4% of pass-block snap 3.8% of pass-block snap 4.6% of pass-block snap 
  Sacks allowed                               11.0                    8.0                     11.0                    8.0                     
  Pass-block wins                             1311/1355  (97%)        1323/1384  (96%)        1307/1359  (96%)        1353/1418  (95%)        
  Run-block wins                              754/1200  (63%)         621/1138  (55%)         677/1116  (61%)         622/1121  (55%)         
  Pancake blocks                              264.0                   215.0                   246.0                   209.0                   
  Holding penalties                           8.0                     4.0                     12.0                    8.0                     
  Team rushing while on field                 1075-4475 (4.2 ypc)     1029-4173 (4.1 ypc)     999-4280 (4.3 ypc)      1009-3893 (3.9 ypc)     
  Team sacks taken while on field             76.0                    89.0                    99.0                    87.0                    
  Protection calls: best call chosen          1243 of 1472 pass snaps 702 of 1509 pass snaps  708 of 1480 pass snaps  728 of 1530 pass snaps  
  Offense momentum from your play             net +379.1  (peak +80.2 net +264.6  (peak +72.6 net +329.3  (peak +75.9 net +270.9  (peak +70.9 
  Average stamina                             82%                     82%                     80%                     81%                     
  Lowest stamina                              34%                     26%                     36%                     17%                     
```

## TE

### 5 games per block
```

TE TE as Travis Kelce TE (TE): overall 78.0 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 2-3, points 88 for / 87 against)
  GAME RATING (his grade): mean 73.7  (+-1.3)  per game [78, 75, 73, 70, 73]
    block           mean 73.4
  average energy 73.6, lowest 9
  Snaps played                                   323
  Targets / catches                              48 / 38
  Catch rate                                     79%  (NFL: elite ~82%, typical ~72%)
  Receiving yards                                317  (2 TD)
  Yards per route run                            1.75  (NFL: elite 2.4, typical ~1.6)
  Interceptions when targeted                    1.0
  Route wins                                     114/181  (63%)
  Run-block wins                                 74/132  (56%)
  Pass-block wins (kept in)                      9/10  (90%)
  Pancake blocks                                 29.0
  Holding penalties                              0.0
  Team rushing while on field                    127-589 (4.6 ypc)
  Coverage reads: best route chosen              168 of 181  (read right 168 times)
  Offense momentum from your play                net +12.2  (peak +7.8, low -6.0)
  Average stamina                                74%
  Lowest stamina                                 9%
  choices used: seal 124, cut 6, sit 119, separate 62, balanced 10

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 3-2, points 123 for / 83 against)
  GAME RATING (his grade): mean 75.2  (+-2.6)  per game [78, 73, 84, 69, 71]
    block           mean 72.9
  average energy 74.7, lowest 15
  Snaps played                                   324
  Targets / catches                              52 / 44
  Catch rate                                     85%  (NFL: elite ~82%, typical ~72%)
  Receiving yards                                388  (3 TD)
  Yards per route run                            2.07  (NFL: elite 2.4, typical ~1.6)
  Interceptions when targeted                    0.0
  Route wins                                     116/187  (62%)
  Run-block wins                                 72/130  (55%)
  Pass-block wins (kept in)                      7/7  (100%)
  Pancake blocks                                 32.0
  Holding penalties                              0.0
  Team rushing while on field                    126-629 (5.0 ypc)
  Coverage reads: best route chosen              128 of 187  (read right 174 times)
  Offense momentum from your play                net +16.2  (peak +8.0, low -5.9)
  Average stamina                                75%
  Lowest stamina                                 15%
  choices used: seal 124, sit 187, anchor 7

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 3-2, points 107 for / 79 against)
  GAME RATING (his grade): mean 72.8  (+-2.0)  per game [77, 75, 74, 66, 72]
    block           mean 74.8
  average energy 72.6, lowest 24
  Snaps played                                   323
  Targets / catches                              46 / 35
  Catch rate                                     76%  (NFL: elite ~82%, typical ~72%)
  Receiving yards                                312  (3 TD)
  Yards per route run                            1.76  (NFL: elite 2.4, typical ~1.6)
  Interceptions when targeted                    1.0
  Route wins                                     102/177  (58%)
  Run-block wins                                 77/135  (57%)
  Pass-block wins (kept in)                      10/11  (91%)
  Pancake blocks                                 30.0
  Holding penalties                              0.0
  Team rushing while on field                    129-541 (4.2 ypc)
  Coverage reads: best route chosen              58 of 177  (read right 164 times)
  Offense momentum from your play                net +7.7  (peak +8.8, low -7.1)
  Average stamina                                73%
  Lowest stamina                                 24%
  choices used: cut 128, separate 177, punch 11

================================================================================================
BLOCK: BALANCED  (5 games: 3-2, points 107 for / 102 against)
  GAME RATING (his grade): mean 73.2  (+-2.2)  per game [81, 70, 76, 69, 70]
    block           mean 68.2
  average energy 75.9, lowest 31
  Snaps played                                   318
  Targets / catches                              49 / 41
  Catch rate                                     84%  (NFL: elite ~82%, typical ~72%)
  Receiving yards                                386  (3 TD)
  Yards per route run                            2.17  (NFL: elite 2.4, typical ~1.6)
  Interceptions when targeted                    0.0
  Route wins                                     110/178  (62%)
  Run-block wins                                 65/130  (50%)
  Pass-block wins (kept in)                      10/10  (100%)
  Pancake blocks                                 23.0
  Holding penalties                              0.0
  Team rushing while on field                    127-585 (4.6 ypc)
  Coverage reads: best route chosen              123 of 178  (read right 164 times)
  Offense momentum from your play                net +4.4  (peak +7.5, low -6.5)
  Average stamina                                76%
  Lowest stamina                                 31%
  choices used: drive 121, sit 178, balanced 10

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 73.7 +-1.3              75.2 +-2.6              72.8 +-2.0              73.2 +-2.2              
  block grade (per game mean)                 73.4 +-4.3              72.9 +-4.7              74.8 +-2.7              68.2 +-4.8              
  rating vs coach (paired)                    -                       +1.5 +-2.3              -1.0 +-0.9              -0.6 +-1.4              
  team points against (total)                 87                      83                      79                      102                     
  Snaps played                                323                     324                     323                     318                     
  Targets / catches                           48 / 38                 52 / 44                 46 / 35                 49 / 41                 
  Catch rate                                  79%  (NFL: elite ~82%,  85%  (NFL: elite ~82%,  76%  (NFL: elite ~82%,  84%  (NFL: elite ~82%,  
  Receiving yards                             317  (2 TD)             388  (3 TD)             312  (3 TD)             386  (3 TD)             
  Yards per route run                         1.75  (NFL: elite 2.4,  2.07  (NFL: elite 2.4,  1.76  (NFL: elite 2.4,  2.17  (NFL: elite 2.4,  
  Interceptions when targeted                 1.0                     0.0                     1.0                     0.0                     
  Route wins                                  114/181  (63%)          116/187  (62%)          102/177  (58%)          110/178  (62%)          
  Run-block wins                              74/132  (56%)           72/130  (55%)           77/135  (57%)           65/130  (50%)           
  Pass-block wins (kept in)                   9/10  (90%)             7/7  (100%)             10/11  (91%)            10/10  (100%)           
  Pancake blocks                              29.0                    32.0                    30.0                    23.0                    
  Holding penalties                           0.0                     0.0                     0.0                     0.0                     
  Team rushing while on field                 127-589 (4.6 ypc)       126-629 (5.0 ypc)       129-541 (4.2 ypc)       127-585 (4.6 ypc)       
  Coverage reads: best route chosen           168 of 181  (read right 128 of 187  (read right 58 of 177  (read right  123 of 178  (read right 
  Offense momentum from your play             net +12.2  (peak +7.8,  net +16.2  (peak +8.0,  net +7.7  (peak +8.8, l net +4.4  (peak +7.5, l 
  Average stamina                             74%                     75%                     73%                     76%                     
  Lowest stamina                              9%                      15%                     24%                     31%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 73.6 +-1.2              72.9 +-1.2              70.5 +-1.2              70.9 +-1.1              
  block grade (per game mean)                 69.7 +-1.7              69.7 +-1.6              69.7 +-1.9              64.4 +-1.8              
  rating vs coach (paired)                    -                       -0.7 +-0.7              -3.1 +-1.1              -2.7 +-1.2              
  team points against (total)                 786                     791                     796                     725                     
  Snaps played                                2501                    2482                    2520                    2523                    
  Targets / catches                           362 / 281               353 / 271               312 / 230               356 / 280               
  Catch rate                                  78%  (NFL: elite ~82%,  77%  (NFL: elite ~82%,  74%  (NFL: elite ~82%,  79%  (NFL: elite ~82%,  
  Receiving yards                             2690  (19 TD)           2683  (15 TD)           2328  (14 TD)           2827  (24 TD)           
  Yards per route run                         1.87  (NFL: elite 2.4,  1.90  (NFL: elite 2.4,  1.61  (NFL: elite 2.4,  1.98  (NFL: elite 2.4,  
  Interceptions when targeted                 5.0                     3.0                     3.0                     4.0                     
  Route wins                                  958/1436  (67%)         903/1413  (64%)         847/1445  (59%)         906/1430  (63%)         
  Run-block wins                              550/1019  (54%)         552/1027  (54%)         550/1024  (54%)         501/1049  (48%)         
  Pass-block wins (kept in)                   40/46  (87%)            37/42  (88%)            45/51  (88%)            40/44  (91%)            
  Pancake blocks                              178.0                   190.0                   202.0                   170.0                   
  Holding penalties                           0.0                     0.0                     0.0                     0.0                     
  Team rushing while on field                 981-4024 (4.1 ypc)      989-3979 (4.0 ypc)      982-4187 (4.3 ypc)      1014-4228 (4.2 ypc)     
  Coverage reads: best route chosen           1258 of 1436  (read rig 997 of 1413  (read righ 396 of 1445  (read righ 998 of 1430  (read righ 
  Offense momentum from your play             net +57.7  (peak +58.4, net +57.6  (peak +58.9, net -5.7  (peak +58.6,  net +6.4  (peak +58.9,  
  Average stamina                             68%                     70%                     69%                     70%                     
  Lowest stamina                              0%                      0%                      0%                      0%                      
```

## WR1

### 5 games per block
```

WR WR1 as Xavier Worthy WR (WR): overall 79.3 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 2-3, points 92 for / 95 against)
  GAME RATING (his grade): mean 59.4  (+-3.1)  per game [61, 70, 59, 55, 52]
    block           mean 55.7
  average energy 89.2, lowest 61
  Snaps played                                   310
  Targets / catches                              30 / 24
  Catch rate                                     80%  (NFL: elite ~75%, typical ~65%)
  Receiving yards                                378  (5 TD)
  Yards per route run                            2.41  (NFL: elite 2.8, typical ~1.7)
  Interceptions when targeted                    2.0
  Route wins                                     78/157  (50%)
  Downfield block wins                           19/84  (23%)
  Pancake blocks                                 6.0
  Holding penalties                              3.0
  Team rushing while on field                    111-544 (4.9 ypc)
  QB trust from your play                        net +2.4  (peak +4.7, low -3.4)
  Coverage reads: best route chosen              136 of 157  (read right 136 times)
  Offense momentum from your play                net +2.1  (peak +5.1, low -5.2)
  Average stamina                                89%
  Lowest stamina                                 61%
  choices used: crack 84, physical 122, finesse 35, sit 117, break_early 40, standard 157

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 4-1, points 128 for / 87 against)
  GAME RATING (his grade): mean 56.8  (+-4.5)  per game [62, 71, 53, 44, 55]
    block           mean 50.1
  average energy 90.0, lowest 66
  Snaps played                                   331
  Targets / catches                              32 / 21
  Catch rate                                     66%  (NFL: elite ~75%, typical ~65%)
  Receiving yards                                328  (2 TD)
  Yards per route run                            2.19  (NFL: elite 2.8, typical ~1.7)
  Interceptions when targeted                    2.0
  Route wins                                     65/150  (43%)
  Downfield block wins                           17/101  (17%)
  Pancake blocks                                 3.0
  Holding penalties                              0.0
  Team rushing while on field                    135-673 (5.0 ypc)
  QB trust from your play                        net -2.8  (peak +4.4, low -4.5)
  Coverage reads: best route chosen              105 of 150  (read right 131 times)
  Offense momentum from your play                net -2.0  (peak +3.6, low -4.0)
  Average stamina                                90%
  Lowest stamina                                 66%
  choices used: stalk 101, balanced 150, sit 150, secure 150

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 1-4, points 102 for / 109 against)
  GAME RATING (his grade): mean 56.2  (+-2.4)  per game [50, 63, 57, 60, 52]
    block           mean 57.2
  average energy 87.8, lowest 60
  Snaps played                                   275
  Targets / catches                              23 / 17
  Catch rate                                     74%  (NFL: elite ~75%, typical ~65%)
  Receiving yards                                290  (5 TD)
  Yards per route run                            2.04  (NFL: elite 2.8, typical ~1.7)
  Interceptions when targeted                    0.0
  Route wins                                     61/142  (43%)
  Downfield block wins                           16/72  (22%)
  Pancake blocks                                 5.0
  Holding penalties                              3.0
  Team rushing while on field                    93-438 (4.7 ypc)
  QB trust from your play                        net -1.9  (peak +4.8, low -3.4)
  Coverage reads: best route chosen              0 of 142  (read right 117 times)
  Offense momentum from your play                net +0.9  (peak +4.2, low -5.3)
  Average stamina                                88%
  Lowest stamina                                 60%
  choices used: crack 72, physical 142, vertical 142, contested 142

================================================================================================
BLOCK: BALANCED  (5 games: 3-2, points 123 for / 109 against)
  GAME RATING (his grade): mean 59.1  (+-4.1)  per game [61, 74, 54, 55, 52]
    block           mean 55.3
  average energy 87.5, lowest 61
  Snaps played                                   317
  Targets / catches                              28 / 15
  Catch rate                                     54%  (NFL: elite ~75%, typical ~65%)
  Receiving yards                                324  (1 TD)
  Yards per route run                            2.40  (NFL: elite 2.8, typical ~1.7)
  Interceptions when targeted                    1.0
  Route wins                                     61/135  (45%)
  Downfield block wins                           25/112  (22%)
  Pancake blocks                                 8.0
  Holding penalties                              0.0
  Team rushing while on field                    136-601 (4.4 ypc)
  QB trust from your play                        net -2.9  (peak +4.9, low -4.6)
  Coverage reads: best route chosen              0 of 135  (read right 111 times)
  Offense momentum from your play                net +2.1  (peak +4.8, low -3.0)
  Average stamina                                87%
  Lowest stamina                                 61%
  choices used: stalk 112, balanced 135, vertical 135, standard 135

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 59.4 +-3.1              56.8 +-4.5              56.2 +-2.4              59.1 +-4.1              
  block grade (per game mean)                 55.7 +-2.5              50.1 +-2.5              57.2 +-3.3              55.3 +-5.3              
  rating vs coach (paired)                    -                       -2.6 +-2.7              -3.2 +-2.6              -0.3 +-1.4              
  team points against (total)                 95                      87                      109                     109                     
  Snaps played                                310                     331                     275                     317                     
  Targets / catches                           30 / 24                 32 / 21                 23 / 17                 28 / 15                 
  Catch rate                                  80%  (NFL: elite ~75%,  66%  (NFL: elite ~75%,  74%  (NFL: elite ~75%,  54%  (NFL: elite ~75%,  
  Receiving yards                             378  (5 TD)             328  (2 TD)             290  (5 TD)             324  (1 TD)             
  Yards per route run                         2.41  (NFL: elite 2.8,  2.19  (NFL: elite 2.8,  2.04  (NFL: elite 2.8,  2.40  (NFL: elite 2.8,  
  Interceptions when targeted                 2.0                     2.0                     0.0                     1.0                     
  Route wins                                  78/157  (50%)           65/150  (43%)           61/142  (43%)           61/135  (45%)           
  Downfield block wins                        19/84  (23%)            17/101  (17%)           16/72  (22%)            25/112  (22%)           
  Pancake blocks                              6.0                     3.0                     5.0                     8.0                     
  Holding penalties                           3.0                     0.0                     3.0                     0.0                     
  Team rushing while on field                 111-544 (4.9 ypc)       135-673 (5.0 ypc)       93-438 (4.7 ypc)        136-601 (4.4 ypc)       
  QB trust from your play                     net +2.4  (peak +4.7, l net -2.8  (peak +4.4, l net -1.9  (peak +4.8, l net -2.9  (peak +4.9, l 
  Coverage reads: best route chosen           136 of 157  (read right 105 of 150  (read right 0 of 142  (read right 1 0 of 135  (read right 1 
  Offense momentum from your play             net +2.1  (peak +5.1, l net -2.0  (peak +3.6, l net +0.9  (peak +4.2, l net +2.1  (peak +4.8, l 
  Average stamina                             89%                     90%                     88%                     87%                     
  Lowest stamina                              61%                     66%                     60%                     61%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 60.0 +-1.5              58.0 +-1.1              56.6 +-1.1              55.8 +-1.1              
  block grade (per game mean)                 58.1 +-1.6              55.0 +-1.3              58.7 +-1.3              53.2 +-1.2              
  rating vs coach (paired)                    -                       -2.0 +-1.4              -3.4 +-1.3              -4.2 +-1.4              
  team points against (total)                 909                     782                     761                     883                     
  Snaps played                                2500                    2525                    2274                    2520                    
  Targets / catches                           223 / 146               222 / 161               181 / 118               203 / 126               
  Catch rate                                  65%  (NFL: elite ~75%,  73%  (NFL: elite ~75%,  65%  (NFL: elite ~75%,  62%  (NFL: elite ~75%,  
  Receiving yards                             2263  (17 TD)           1987  (8 TD)            1599  (13 TD)           1962  (11 TD)           
  Yards per route run                         1.91  (NFL: elite 2.8,  1.73  (NFL: elite 2.8,  1.52  (NFL: elite 2.8,  1.66  (NFL: elite 2.8,  
  Interceptions when targeted                 6.0                     2.0                     4.0                     6.0                     
  Route wins                                  629/1185  (53%)         544/1146  (47%)         478/1053  (45%)         509/1179  (43%)         
  Downfield block wins                        183/726  (25%)          161/758  (21%)          175/679  (26%)          139/727  (19%)          
  Pancake blocks                              58.0                    60.0                    60.0                    48.0                    
  Holding penalties                           15.0                    0.0                     19.0                    0.0                     
  Team rushing while on field                 947-4174 (4.4 ypc)      1041-4135 (4.0 ypc)     907-3636 (4.0 ypc)      993-4146 (4.2 ypc)      
  QB trust from your play                     net +19.4  (peak +40.6, net +9.5  (peak +36.9,  net -18.6  (peak +35.1, net -32.6  (peak +35.0, 
  Coverage reads: best route chosen           984 of 1185  (read righ 827 of 1146  (read righ 0 of 1053  (read right  0 of 1179  (read right  
  Offense momentum from your play             net +17.5  (peak +37.2, net +25.2  (peak +27.8, net +2.0  (peak +29.9,  net +9.8  (peak +29.8,  
  Average stamina                             88%                     91%                     86%                     89%                     
  Lowest stamina                              50%                     56%                     44%                     50%                     
```

## RB

### 5 games per block
```

RB RB as Isiah Pacheco RB (RB): overall 75.1 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 4-1, points 119 for / 69 against)
  GAME RATING (his grade): mean 64.4  (+-5.3)  per game [75, 44, 66, 67, 69]
  average energy 89.3, lowest 76
  Snaps played                                   204
  Carries / yards                                85 / 431
  Yards per carry                                5.1  (NFL: average ~4.3, elite ~5.5)
  Touchdowns (rushing / receiving)               4 / 0
  First downs rushing                            30.0
  Carries that beat the first tackler            36/85  (42%)
  Broken tackles (second-level wins)             21.0
  Explosive runs (10+ yds)                       11.0
  Tackles for loss                               10.0
  Fumbles (lost)                                 1 (1)
  Targets / catches                              19 / 10
  Receiving yards                                89.0
  Route wins                                     35/112  (31%)
  Pass pickup wins                               n/a
  Lead blocks won                                4/6  (67%)
  Approach: best chosen (read right)             168 of 198  (168)
  Defense wear-down from your running            net +5.8  (peak +3.5, low -2.2)
  Offense momentum from your play                net -15.8  (peak +4.7, low -7.6)
  Average stamina                                89%
  Lowest stamina                                 76%
  choices used: press 15, cutback 24, downhill 21, bounce 26, balanced 37, shoulder 49, separate 33, settle 79, dive 7

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 2-3, points 97 for / 92 against)
  GAME RATING (his grade): mean 58.5  (+-2.0)  per game [56, 63, 52, 63, 59]
  average energy 89.9, lowest 76
  Snaps played                                   207
  Carries / yards                                75 / 293
  Yards per carry                                3.9  (NFL: average ~4.3, elite ~5.5)
  Touchdowns (rushing / receiving)               1 / 1
  First downs rushing                            16.0
  Carries that beat the first tackler            38/75  (51%)
  Broken tackles (second-level wins)             21.0
  Explosive runs (10+ yds)                       4.0
  Tackles for loss                               10.0
  Fumbles (lost)                                 0 (0)
  Targets / catches                              19 / 16
  Receiving yards                                62.0
  Route wins                                     45/122  (37%)
  Pass pickup wins                               1/1  (100%)
  Lead blocks won                                4/8  (50%)
  Approach: best chosen (read right)             91 of 198  (176)
  Defense wear-down from your running            net +7.3  (peak +3.9, low -1.9)
  Offense momentum from your play                net -11.4  (peak +4.5, low -6.3)
  Average stamina                                90%
  Lowest stamina                                 76%
  choices used: standard 76, protect 76, settle 122, anchor 1, fall 11

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 2-3, points 88 for / 82 against)
  GAME RATING (his grade): mean 63.7  (+-4.0)  per game [58, 64, 52, 68, 76]
  average energy 89.1, lowest 76
  Snaps played                                   195
  Carries / yards                                64 / 346
  Yards per carry                                5.4  (NFL: average ~4.3, elite ~5.5)
  Touchdowns (rushing / receiving)               1 / 0
  First downs rushing                            21.0
  Carries that beat the first tackler            32/64  (50%)
  Broken tackles (second-level wins)             19.0
  Explosive runs (10+ yds)                       6.0
  Tackles for loss                               12.0
  Fumbles (lost)                                 5 (2)
  Targets / catches                              19 / 12
  Receiving yards                                58.0
  Route wins                                     37/119  (31%)
  Pass pickup wins                               9/10  (90%)
  Lead blocks won                                2/2  (100%)
  Approach: best chosen (read right)             10 of 183  (159)
  Defense wear-down from your running            net +7.9  (peak +3.6, low -1.3)
  Offense momentum from your play                net -9.1  (peak +4.4, low -6.6)
  Average stamina                                89%
  Lowest stamina                                 76%
  choices used: bounce 64, shoulder 64, vertical 119, cut 10, dive 4

================================================================================================
BLOCK: BALANCED  (5 games: 3-2, points 117 for / 92 against)
  GAME RATING (his grade): mean 61.4  (+-4.8)  per game [79, 60, 53, 53, 63]
  average energy 89.7, lowest 73
  Snaps played                                   196
  Carries / yards                                81 / 357
  Yards per carry                                4.4  (NFL: average ~4.3, elite ~5.5)
  Touchdowns (rushing / receiving)               2 / 0
  First downs rushing                            19.0
  Carries that beat the first tackler            38/81  (47%)
  Broken tackles (second-level wins)             22.0
  Explosive runs (10+ yds)                       5.0
  Tackles for loss                               11.0
  Fumbles (lost)                                 1 (0)
  Targets / catches                              17 / 12
  Receiving yards                                74.0
  Route wins                                     34/104  (33%)
  Pass pickup wins                               1/1  (100%)
  Lead blocks won                                4/7  (57%)
  Approach: best chosen (read right)             0 of 188  (169)
  Defense wear-down from your running            net +7.1  (peak +3.5, low -1.8)
  Offense momentum from your play                net -13.7  (peak +4.3, low -5.9)
  Average stamina                                90%
  Lowest stamina                                 73%
  choices used: standard 84, balanced 84, vertical 104, balanced 1, fall 6

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 64.4 +-5.3              58.5 +-2.0              63.7 +-4.0              61.4 +-4.8              
  rating vs coach (paired)                    -                       -5.8 +-6.6              -0.7 +-6.9              -3.0 +-5.7              
  team points against (total)                 69                      92                      82                      92                      
  Snaps played                                204                     207                     195                     196                     
  Carries / yards                             85 / 431                75 / 293                64 / 346                81 / 357                
  Yards per carry                             5.1  (NFL: average ~4.3 3.9  (NFL: average ~4.3 5.4  (NFL: average ~4.3 4.4  (NFL: average ~4.3 
  Touchdowns (rushing / receiving)            4 / 0                   1 / 1                   1 / 0                   2 / 0                   
  First downs rushing                         30.0                    16.0                    21.0                    19.0                    
  Carries that beat the first tackler         36/85  (42%)            38/75  (51%)            32/64  (50%)            38/81  (47%)            
  Broken tackles (second-level wins)          21.0                    21.0                    19.0                    22.0                    
  Explosive runs (10+ yds)                    11.0                    4.0                     6.0                     5.0                     
  Tackles for loss                            10.0                    10.0                    12.0                    11.0                    
  Fumbles (lost)                              1 (1)                   0 (0)                   5 (2)                   1 (0)                   
  Targets / catches                           19 / 10                 19 / 16                 19 / 12                 17 / 12                 
  Receiving yards                             89.0                    62.0                    58.0                    74.0                    
  Route wins                                  35/112  (31%)           45/122  (37%)           37/119  (31%)           34/104  (33%)           
  Pass pickup wins                            n/a                     1/1  (100%)             9/10  (90%)             1/1  (100%)             
  Lead blocks won                             4/6  (67%)              4/8  (50%)              2/2  (100%)             4/7  (57%)              
  Approach: best chosen (read right)          168 of 198  (168)       91 of 198  (176)        10 of 183  (159)        0 of 188  (169)         
  Defense wear-down from your running         net +5.8  (peak +3.5, l net +7.3  (peak +3.9, l net +7.9  (peak +3.6, l net +7.1  (peak +3.5, l 
  Offense momentum from your play             net -15.8  (peak +4.7,  net -11.4  (peak +4.5,  net -9.1  (peak +4.4, l net -13.7  (peak +4.3,  
  Average stamina                             89%                     90%                     89%                     90%                     
  Lowest stamina                              76%                     76%                     76%                     73%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 62.3 +-1.6              62.1 +-1.5              63.9 +-2.0              60.7 +-1.5              
  rating vs coach (paired)                    -                       -0.2 +-1.4              +1.6 +-2.3              -1.6 +-1.9              
  team points against (total)                 823                     742                     857                     765                     
  Snaps played                                1611                    1678                    1442                    1566                    
  Carries / yards                             612 / 2799              611 / 2642              537 / 2858              589 / 2617              
  Yards per carry                             4.6  (NFL: average ~4.3 4.3  (NFL: average ~4.3 5.3  (NFL: average ~4.3 4.4  (NFL: average ~4.3 
  Touchdowns (rushing / receiving)            13 / 4                  10 / 5                  14 / 2                  13 / 1                  
  First downs rushing                         152.0                   153.0                   168.0                   155.0                   
  Carries that beat the first tackler         295/612  (48%)          289/611  (47%)          262/537  (49%)          264/589  (45%)          
  Broken tackles (second-level wins)          158.0                   150.0                   134.0                   147.0                   
  Explosive runs (10+ yds)                    20.0                    28.0                    41.0                    23.0                    
  Tackles for loss                            78.0                    82.0                    95.0                    82.0                    
  Fumbles (lost)                              12 (7)                  3 (3)                   22 (14)                 9 (4)                   
  Targets / catches                           180 / 114               169 / 112               155 / 98                135 / 77                
  Receiving yards                             732.0                   868.0                   561.0                   594.0                   
  Route wins                                  310/914  (34%)          323/986  (33%)          262/827  (32%)          252/903  (28%)          
  Pass pickup wins                            28/30  (93%)            30/32  (94%)            28/30  (93%)            28/31  (90%)            
  Lead blocks won                             19/41  (46%)            14/35  (40%)            21/38  (55%)            18/38  (47%)            
  Approach: best chosen (read right)          1278 of 1540  (1306)    684 of 1611  (1338)     132 of 1374  (1185)     0 of 1497  (1275)       
  Defense wear-down from your running         net +46.2  (peak +29.1, net +53.0  (peak +28.2, net +50.8  (peak +29.0, net +39.3  (peak +27.4, 
  Offense momentum from your play             net -120.2  (peak +36.1 net -104.3  (peak +38.1 net -88.7  (peak +40.9, net -139.3  (peak +34.6 
  Average stamina                             90%                     90%                     89%                     89%                     
  Lowest stamina                              65%                     71%                     69%                     65%                     
```

## DE_L

### 5 games per block
```

DL DE_L as George Karlaftis DL (DE): overall 80.7 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 4-1, points 115 for / 96 against)
  GAME RATING (his grade): mean 48.7  (+-2.8)  per game [41, 53, 54, 43, 51]
    run             mean 58.5
    rush            mean 50.3
  average energy 87.5, lowest 68
  Snaps played                                   232
  Pressure rate                                  4.0% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              5 / 0.0
  Dominant rushes (you beat him cleanly)         1.0
  Run-stop wins                                  25/84  (30%)
  Tackles                                        5  (3 solo, 2 assists)
  Tackles for loss                               2.0
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  7.0
  Free chases that got there                     1/3  (33%)
  Offside penalties                              6.0
  Opponent rushing while on field                81-316 (3.9 ypc)
  Sacks by the defense while on field            5.0
  Get-off reads: best chosen (read right)        142 of 214  (142)
  QB rattled by your pressure                    net -8.2  (peak +0.4, low -1.6)
  Defense momentum from your play                net -38.8  (peak +2.1, low -8.0)
  Average stamina                                87%
  Lowest stamina                                 68%
  choices used: penetrate 79, stack 6, delay 81, jump 127, react 6, speed 129

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 1-4, points 96 for / 130 against)
  GAME RATING (his grade): mean 55.3  (+-2.3)  per game [56, 53, 50, 54, 63]
    run             mean 61.8
    rush            mean 52.2
  average energy 84.7, lowest 50
  Snaps played                                   241
  Pressure rate                                  4.7% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              6 / 1.0
  Dominant rushes (you beat him cleanly)         0.0
  Run-stop wins                                  35/105  (33%)
  Tackles                                        11  (8 solo, 3 assists)
  Tackles for loss                               3.5
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  7.0
  Free chases that got there                     0/1  (0%)
  Offside penalties                              0.0
  Opponent rushing while on field                99-377 (3.8 ypc)
  Sacks by the defense while on field            8.0
  Get-off reads: best chosen (read right)        0 of 234  (155)
  QB rattled by your pressure                    net -8.4  (peak +0.9, low -1.7)
  Defense momentum from your play                net -34.7  (peak +3.2, low -8.2)
  Average stamina                                85%
  Lowest stamina                                 50%
  choices used: stack 105, react 234, balanced 129

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 2-3, points 104 for / 118 against)
  GAME RATING (his grade): mean 55.7  (+-4.4)  per game [67, 63, 54, 43, 50]
    run             mean 61.3
    rush            mean 61.5
  average energy 83.7, lowest 23
  Snaps played                                   204
  Pressure rate                                  8.3% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              9 / 0.0
  Dominant rushes (you beat him cleanly)         4.0
  Run-stop wins                                  26/79  (33%)
  Tackles                                        7  (4 solo, 3 assists)
  Tackles for loss                               4.0
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  11.0
  Free chases that got there                     1/3  (33%)
  Offside penalties                              6.0
  Opponent rushing while on field                76-347 (4.6 ypc)
  Sacks by the defense while on field            4.0
  Get-off reads: best chosen (read right)        110 of 194  (127)
  QB rattled by your pressure                    net -5.5  (peak +1.4, low -1.6)
  Defense momentum from your play                net -31.7  (peak +3.3, low -8.1)
  Average stamina                                84%
  Lowest stamina                                 23%
  choices used: penetrate 82, stack 2, jump 192, react 2, spin 110

================================================================================================
BLOCK: BALANCED  (5 games: 1-4, points 96 for / 130 against)
  GAME RATING (his grade): mean 55.3  (+-2.3)  per game [56, 53, 50, 54, 63]
    run             mean 61.8
    rush            mean 52.2
  average energy 84.7, lowest 50
  Snaps played                                   241
  Pressure rate                                  4.7% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              6 / 1.0
  Dominant rushes (you beat him cleanly)         0.0
  Run-stop wins                                  35/105  (33%)
  Tackles                                        11  (8 solo, 3 assists)
  Tackles for loss                               3.5
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  7.0
  Free chases that got there                     0/1  (0%)
  Offside penalties                              0.0
  Opponent rushing while on field                99-377 (3.8 ypc)
  Sacks by the defense while on field            8.0
  Get-off reads: best chosen (read right)        0 of 234  (155)
  QB rattled by your pressure                    net -8.4  (peak +0.9, low -1.7)
  Defense momentum from your play                net -34.7  (peak +3.2, low -8.2)
  Average stamina                                85%
  Lowest stamina                                 50%
  choices used: stack 105, react 234, balanced 129

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 48.7 +-2.8              55.3 +-2.3              55.7 +-4.4              55.3 +-2.3              
  run grade (per game mean)                   58.5 +-3.0              61.8 +-4.5              61.3 +-5.0              61.8 +-4.5              
  rush grade (per game mean)                  50.3 +-5.5              52.2 +-3.8              61.5 +-5.4              52.2 +-3.8              
  rating vs coach (paired)                    -                       +6.6 +-3.9              +7.0 +-5.2              +6.6 +-3.9              
  team points against (total)                 96                      130                     118                     130                     
  Snaps played                                232                     241                     204                     241                     
  Pressure rate                               4.0% of rushes  (NFL: a 4.7% of rushes  (NFL: a 8.3% of rushes  (NFL: a 4.7% of rushes  (NFL: a 
  Pressures / sacks                           5 / 0.0                 6 / 1.0                 9 / 0.0                 6 / 1.0                 
  Dominant rushes (you beat him cleanly)      1.0                     0.0                     4.0                     0.0                     
  Run-stop wins                               25/84  (30%)            35/105  (33%)           26/79  (33%)            35/105  (33%)           
  Tackles                                     5  (3 solo, 2 assists)  11  (8 solo, 3 assists) 7  (4 solo, 3 assists)  11  (8 solo, 3 assists) 
  Tackles for loss                            2.0                     3.5                     4.0                     3.5                     
  Forced fumbles / recoveries                 0 / 0                   0 / 0                   0 / 0                   0 / 0                   
  Run stuffs (0 or fewer yards)               7.0                     7.0                     11.0                    7.0                     
  Free chases that got there                  1/3  (33%)              0/1  (0%)               1/3  (33%)              0/1  (0%)               
  Offside penalties                           6.0                     0.0                     6.0                     0.0                     
  Opponent rushing while on field             81-316 (3.9 ypc)        99-377 (3.8 ypc)        76-347 (4.6 ypc)        99-377 (3.8 ypc)        
  Sacks by the defense while on field         5.0                     8.0                     4.0                     8.0                     
  Get-off reads: best chosen (read right)     142 of 214  (142)       0 of 234  (155)         110 of 194  (127)       0 of 234  (155)         
  QB rattled by your pressure                 net -8.2  (peak +0.4, l net -8.4  (peak +0.9, l net -5.5  (peak +1.4, l net -8.4  (peak +0.9, l 
  Defense momentum from your play             net -38.8  (peak +2.1,  net -34.7  (peak +3.2,  net -31.7  (peak +3.3,  net -34.7  (peak +3.2,  
  Average stamina                             87%                     85%                     84%                     85%                     
  Lowest stamina                              68%                     50%                     23%                     50%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 58.5 +-2.0              55.5 +-1.3              58.4 +-2.0              55.5 +-1.3              
  run grade (per game mean)                   64.4 +-2.2              60.1 +-1.7              64.5 +-1.8              60.1 +-1.7              
  rush grade (per game mean)                  60.3 +-2.3              52.8 +-1.6              62.3 +-2.4              52.8 +-1.6              
  rating vs coach (paired)                    -                       -3.0 +-2.0              -0.1 +-2.4              -3.0 +-2.0              
  team points against (total)                 692                     792                     849                     792                     
  Snaps played                                1823                    1917                    1594                    1917                    
  Pressure rate                               8.1% of rushes  (NFL: a 5.0% of rushes  (NFL: a 9.1% of rushes  (NFL: a 5.0% of rushes  (NFL: a 
  Pressures / sacks                           83 / 13.5               54 / 13.5               83 / 15.5               54 / 13.5               
  Dominant rushes (you beat him cleanly)      25.0                    16.0                    24.0                    16.0                    
  Run-stop wins                               252/688  (37%)          245/765  (32%)          208/566  (37%)          245/765  (32%)          
  Tackles                                     83  (50 solo, 33 assist 71  (50 solo, 21 assist 69  (48 solo, 21 assist 71  (50 solo, 21 assist 
  Tackles for loss                            40.5                    31.0                    38.0                    31.0                    
  Forced fumbles / recoveries                 1 / 1                   1 / 0                   2 / 1                   1 / 0                   
  Run stuffs (0 or fewer yards)               96.0                    71.0                    87.0                    71.0                    
  Free chases that got there                  6/21  (29%)             4/14  (29%)             6/21  (29%)             4/14  (29%)             
  Offside penalties                           29.0                    0.0                     46.0                    0.0                     
  Opponent rushing while on field             667-2599 (3.9 ypc)      732-2985 (4.1 ypc)      559-2069 (3.7 ypc)      732-2985 (4.1 ypc)      
  Sacks by the defense while on field         75.0                    77.0                    58.0                    77.0                    
  Get-off reads: best chosen (read right)     1173 of 1739  (1173)    0 of 1840  (1252)       940 of 1526  (1059)     0 of 1840  (1252)       
  QB rattled by your pressure                 net -49.3  (peak +14.2, net -62.3  (peak +12.8, net -39.4  (peak +15.3, net -62.3  (peak +12.8, 
  Defense momentum from your play             net -263.5  (peak +28.7 net -278.6  (peak +30.8 net -232.2  (peak +30.4 net -278.6  (peak +30.8 
  Average stamina                             87%                     87%                     86%                     87%                     
  Lowest stamina                              52%                     54%                     50%                     54%                     
```

## DT_L

### 5 games per block
```

DL DT_L as Chris Jones DL (DT): overall 90.6 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 3-2, points 126 for / 85 against)
  GAME RATING (his grade): mean 68.5  (+-7.5)  per game [91, 73, 67, 44, 68]
    run             mean 67.3
    rush            mean 74.2
  average energy 88.2, lowest 65
  Snaps played                                   211
  Pressure rate                                  14.0% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              16 / 5.0
  Dominant rushes (you beat him cleanly)         3.0
  Run-stop wins                                  25/62  (40%)
  Tackles                                        17  (12 solo, 5 assists)
  Tackles for loss                               7.0
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  11.0
  Free chases that got there                     8/29  (28%)
  Offside penalties                              5.0
  Opponent rushing while on field                71-332 (4.7 ypc)
  Sacks by the defense while on field            14.0
  Get-off reads: best chosen (read right)        130 of 181  (130)
  QB rattled by your pressure                    net -2.2  (peak +2.5, low -1.7)
  Defense momentum from your play                net -22.8  (peak +4.5, low -6.2)
  Average stamina                                88%
  Lowest stamina                                 65%
  choices used: penetrate 62, delay 57, jump 124, speed 119

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 3-2, points 109 for / 131 against)
  GAME RATING (his grade): mean 56.1  (+-4.8)  per game [50, 67, 64, 41, 58]
    run             mean 54.9
    rush            mean 56.7
  average energy 89.0, lowest 66
  Snaps played                                   225
  Pressure rate                                  6.4% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              8 / 2.0
  Dominant rushes (you beat him cleanly)         3.0
  Run-stop wins                                  20/81  (25%)
  Tackles                                        9  (7 solo, 2 assists)
  Tackles for loss                               3.0
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  5.0
  Free chases that got there                     6/18  (33%)
  Offside penalties                              0.0
  Opponent rushing while on field                86-432 (5.0 ypc)
  Sacks by the defense while on field            8.0
  Get-off reads: best chosen (read right)        0 of 206  (146)
  QB rattled by your pressure                    net -6.6  (peak +2.1, low -1.9)
  Defense momentum from your play                net -36.6  (peak +3.4, low -7.6)
  Average stamina                                89%
  Lowest stamina                                 66%
  choices used: stack 81, react 206, balanced 125

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 2-3, points 72 for / 101 against)
  GAME RATING (his grade): mean 65.0  (+-4.0)  per game [76, 64, 68, 65, 51]
    run             mean 71.0
    rush            mean 70.7
  average energy 85.6, lowest 54
  Snaps played                                   208
  Pressure rate                                  12.7% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              14 / 1.0
  Dominant rushes (you beat him cleanly)         8.0
  Run-stop wins                                  29/59  (49%)
  Tackles                                        8  (4 solo, 4 assists)
  Tackles for loss                               3.5
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  9.0
  Free chases that got there                     8/28  (29%)
  Offside penalties                              8.0
  Opponent rushing while on field                75-317 (4.2 ypc)
  Sacks by the defense while on field            6.0
  Get-off reads: best chosen (read right)        115 of 177  (131)
  QB rattled by your pressure                    net -2.7  (peak +2.3, low -1.5)
  Defense momentum from your play                net -21.6  (peak +5.4, low -8.4)
  Average stamina                                86%
  Lowest stamina                                 54%
  choices used: penetrate 61, stack 1, jump 176, react 1, spin 115

================================================================================================
BLOCK: BALANCED  (5 games: 3-2, points 109 for / 131 against)
  GAME RATING (his grade): mean 56.1  (+-4.8)  per game [50, 67, 64, 41, 58]
    run             mean 54.9
    rush            mean 56.7
  average energy 89.0, lowest 66
  Snaps played                                   225
  Pressure rate                                  6.4% of rushes  (NFL: average 10.3%, best ~17%)
  Pressures / sacks                              8 / 2.0
  Dominant rushes (you beat him cleanly)         3.0
  Run-stop wins                                  20/81  (25%)
  Tackles                                        9  (7 solo, 2 assists)
  Tackles for loss                               3.0
  Forced fumbles / recoveries                    0 / 0
  Run stuffs (0 or fewer yards)                  5.0
  Free chases that got there                     6/18  (33%)
  Offside penalties                              0.0
  Opponent rushing while on field                86-432 (5.0 ypc)
  Sacks by the defense while on field            8.0
  Get-off reads: best chosen (read right)        0 of 206  (146)
  QB rattled by your pressure                    net -6.6  (peak +2.1, low -1.9)
  Defense momentum from your play                net -36.6  (peak +3.4, low -7.6)
  Average stamina                                89%
  Lowest stamina                                 66%
  choices used: stack 81, react 206, balanced 125

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 68.5 +-7.5              56.1 +-4.8              65.0 +-4.0              56.1 +-4.8              
  run grade (per game mean)                   67.3 +-3.3              54.9 +-4.2              71.0 +-4.7              54.9 +-4.2              
  rush grade (per game mean)                  74.2 +-6.5              56.7 +-5.2              70.7 +-4.5              56.7 +-5.2              
  rating vs coach (paired)                    -                       -12.4 +-7.1             -3.5 +-6.8              -12.4 +-7.1             
  team points against (total)                 85                      131                     101                     131                     
  Snaps played                                211                     225                     208                     225                     
  Pressure rate                               14.0% of rushes  (NFL:  6.4% of rushes  (NFL: a 12.7% of rushes  (NFL:  6.4% of rushes  (NFL: a 
  Pressures / sacks                           16 / 5.0                8 / 2.0                 14 / 1.0                8 / 2.0                 
  Dominant rushes (you beat him cleanly)      3.0                     3.0                     8.0                     3.0                     
  Run-stop wins                               25/62  (40%)            20/81  (25%)            29/59  (49%)            20/81  (25%)            
  Tackles                                     17  (12 solo, 5 assists 9  (7 solo, 2 assists)  8  (4 solo, 4 assists)  9  (7 solo, 2 assists)  
  Tackles for loss                            7.0                     3.0                     3.5                     3.0                     
  Forced fumbles / recoveries                 0 / 0                   0 / 0                   0 / 0                   0 / 0                   
  Run stuffs (0 or fewer yards)               11.0                    5.0                     9.0                     5.0                     
  Free chases that got there                  8/29  (28%)             6/18  (33%)             8/28  (29%)             6/18  (33%)             
  Offside penalties                           5.0                     0.0                     8.0                     0.0                     
  Opponent rushing while on field             71-332 (4.7 ypc)        86-432 (5.0 ypc)        75-317 (4.2 ypc)        86-432 (5.0 ypc)        
  Sacks by the defense while on field         14.0                    8.0                     6.0                     8.0                     
  Get-off reads: best chosen (read right)     130 of 181  (130)       0 of 206  (146)         115 of 177  (131)       0 of 206  (146)         
  QB rattled by your pressure                 net -2.2  (peak +2.5, l net -6.6  (peak +2.1, l net -2.7  (peak +2.3, l net -6.6  (peak +2.1, l 
  Defense momentum from your play             net -22.8  (peak +4.5,  net -36.6  (peak +3.4,  net -21.6  (peak +5.4,  net -36.6  (peak +3.4,  
  Average stamina                             88%                     89%                     86%                     89%                     
  Lowest stamina                              65%                     66%                     54%                     66%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 58.8 +-1.9              64.4 +-2.0              64.6 +-2.0              64.4 +-2.0              
  run grade (per game mean)                   66.4 +-1.8              64.8 +-2.1              65.4 +-1.7              64.8 +-2.1              
  rush grade (per game mean)                  61.5 +-2.1              64.2 +-2.4              71.0 +-2.6              64.2 +-2.4              
  rating vs coach (paired)                    -                       +5.6 +-2.3              +5.7 +-2.2              +5.6 +-2.3              
  team points against (total)                 842                     877                     820                     877                     
  Snaps played                                1860                    1913                    1570                    1913                    
  Pressure rate                               8.5% of rushes  (NFL: a 9.9% of rushes  (NFL: a 13.6% of rushes  (NFL:  9.9% of rushes  (NFL: a 
  Pressures / sacks                           85 / 19.5               101 / 16.0              112 / 18.0              101 / 16.0              
  Dominant rushes (you beat him cleanly)      31.0                    31.0                    41.0                    31.0                    
  Run-stop wins                               233/593  (39%)          247/666  (37%)          194/499  (39%)          247/666  (37%)          
  Tackles                                     92  (61 solo, 31 assist 92  (63 solo, 29 assist 77  (54 solo, 23 assist 92  (63 solo, 29 assist 
  Tackles for loss                            38.0                    35.5                    31.5                    35.5                    
  Forced fumbles / recoveries                 2 / 2                   3 / 2                   3 / 1                   3 / 2                   
  Run stuffs (0 or fewer yards)               83.0                    71.0                    66.0                    71.0                    
  Free chases that got there                  63/212  (30%)           61/215  (28%)           51/197  (26%)           61/215  (28%)           
  Offside penalties                           41.0                    0.0                     46.0                    0.0                     
  Opponent rushing while on field             692-2674 (3.9 ypc)      769-3203 (4.2 ypc)      586-2447 (4.2 ypc)      769-3203 (4.2 ypc)      
  Sacks by the defense while on field         57.0                    63.0                    56.0                    63.0                    
  Get-off reads: best chosen (read right)     1119 of 1635  (1119)    0 of 1691  (1194)       849 of 1370  (921)      0 of 1691  (1194)       
  QB rattled by your pressure                 net -42.9  (peak +17.8, net -40.9  (peak +16.2, net -15.8  (peak +18.1, net -40.9  (peak +16.2, 
  Defense momentum from your play             net -234.0  (peak +34.6 net -206.1  (peak +29.8 net -179.3  (peak +29.7 net -206.1  (peak +29.8 
  Average stamina                             86%                     86%                     86%                     86%                     
  Lowest stamina                              31%                     56%                     45%                     56%                     
```

## LB_M

### 5 games per block
```

LB LB_M as Nick Bolton LB (LB): overall 82.0 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 3-2, points 104 for / 77 against)
  GAME RATING (his grade): mean 67.0  (+-2.8)  per game [56, 68, 69, 68, 73]
    coverage        mean 62.2
    run             mean 73.7
    blitz           mean 50.5
  average energy 80.5, lowest 51
  Snaps played                                   280
  Tackles                                        20  (17 solo, 3 assists)
  Tackles for loss                               4.0
  Forced fumbles / recoveries                    1 / 1
  Missed tackles                                 0 of 20 attempts  (0%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        32/91  (35%)
  Run stops (3 yards or less after your fit)     17.0
  Coverage snaps / targets                       86 / 12
  Completions / yards allowed                    8 / 100
  Yards per coverage snap                        1.16  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                0 / 0
  Incomplete: QB missed / dropped                4 / 0
  QB pressures / sacks                           0 / 1.0
  Pressure rate (blitz reps won)                 0/32  (0%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent rushing while on field                96-373 (3.9 ypc)
  Key reads: best chosen (read right)            187 of 252  (175)
  Run-stuff meter from your play                 net -0.9  (peak +3.0, low -3.2)
  Defense momentum from your play                net -19.8  (peak +4.5, low -7.3)
  Average stamina                                81%
  Lowest stamina                                 51%
  choices used: drop 166, attack 86, collision 49, drop 22, standard 18, take_on 62, slip 11, speed 32

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 2-3, points 121 for / 105 against)
  GAME RATING (his grade): mean 59.4  (+-0.9)  per game [59, 57, 62, 59, 60]
    coverage        mean 57.7
    run             mean 60.0
    blitz           mean 50.5
  average energy 80.8, lowest 50
  Snaps played                                   282
  Tackles                                        16  (13 solo, 3 assists)
  Tackles for loss                               5.0
  Forced fumbles / recoveries                    1 / 0
  Missed tackles                                 1 of 17 attempts  (6%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        22/91  (24%)
  Run stops (3 yards or less after your fit)     13.0
  Coverage snaps / targets                       102 / 18
  Completions / yards allowed                    11 / 96
  Yards per coverage snap                        0.94  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                2 / 1
  Incomplete: QB missed / dropped                4 / 0
  QB pressures / sacks                           0 / 1.0
  Pressure rate (blitz reps won)                 0/33  (0%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent rushing while on field                94-430 (4.6 ypc)
  Key reads: best chosen (read right)            0 of 262  (171)
  Run-stuff meter from your play                 net -5.8  (peak +2.4, low -4.0)
  Defense momentum from your play                net -27.7  (peak +4.7, low -8.2)
  Average stamina                                81%
  Lowest stamina                                 50%
  choices used: standard 262, drop 83, standard 91, balanced 33

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 1-4, points 81 for / 101 against)
  GAME RATING (his grade): mean 61.0  (+-3.3)  per game [58, 72, 62, 52, 61]
    coverage        mean 56.4
    run             mean 65.3
    blitz           mean 56.4
  average energy 81.1, lowest 50
  Snaps played                                   254
  Tackles                                        15  (10 solo, 5 assists)
  Tackles for loss                               2.0
  Forced fumbles / recoveries                    1 / 0
  Missed tackles                                 1 of 16 attempts  (6%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        21/80  (26%)
  Run stops (3 yards or less after your fit)     9.0
  Coverage snaps / targets                       76 / 15
  Completions / yards allowed                    11 / 139
  Yards per coverage snap                        1.83  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                3 / 0
  Incomplete: QB missed / dropped                2 / 0
  QB pressures / sacks                           1 / 0.0
  Pressure rate (blitz reps won)                 1/29  (3%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  1.0
  Opponent rushing while on field                93-446 (4.8 ypc)
  Key reads: best chosen (read right)            80 of 219  (137)
  Run-stuff meter from your play                 net -4.6  (peak +2.9, low -3.7)
  Defense momentum from your play                net -24.6  (peak +4.6, low -8.2)
  Average stamina                                81%
  Lowest stamina                                 50%
  choices used: attack 219, collision 59, take_on 80, spin 29

================================================================================================
BLOCK: BALANCED  (5 games: 4-1, points 143 for / 117 against)
  GAME RATING (his grade): mean 60.7  (+-1.9)  per game [59, 56, 67, 61, 61]
    coverage        mean 64.6
    run             mean 60.6
    blitz           mean 53.1
  average energy 82.0, lowest 51
  Snaps played                                   282
  Tackles                                        16  (11 solo, 5 assists)
  Tackles for loss                               4.0
  Forced fumbles / recoveries                    1 / 0
  Missed tackles                                 1 of 17 attempts  (6%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        20/87  (23%)
  Run stops (3 yards or less after your fit)     11.0
  Coverage snaps / targets                       90 / 12
  Completions / yards allowed                    7 / 51
  Yards per coverage snap                        0.57  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                2 / 1
  Incomplete: QB missed / dropped                3 / 0
  QB pressures / sacks                           1 / 2.0
  Pressure rate (blitz reps won)                 1/37  (3%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent rushing while on field                93-499 (5.4 ypc)
  Key reads: best chosen (read right)            0 of 252  (163)
  Run-stuff meter from your play                 net -6.4  (peak +2.3, low -3.8)
  Defense momentum from your play                net -23.7  (peak +5.8, low -8.1)
  Average stamina                                82%
  Lowest stamina                                 51%
  choices used: standard 252, standard 72, standard 87, balanced 37

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 67.0 +-2.8              59.4 +-0.9              61.0 +-3.3              60.7 +-1.9              
  coverage grade (per game mean)              62.2 +-4.9              57.7 +-4.9              56.4 +-3.7              64.6 +-4.9              
  run grade (per game mean)                   73.7 +-2.8              60.0 +-3.5              65.3 +-4.1              60.6 +-4.2              
  blitz grade (per game mean)                 50.5 +-1.5              50.5 +-1.6              56.4 +-6.1              53.1 +-2.9              
  rating vs coach (paired)                    -                       -7.6 +-2.8              -6.0 +-3.9              -6.3 +-3.0              
  team points against (total)                 77                      105                     101                     117                     
  Snaps played                                280                     282                     254                     282                     
  Tackles                                     20  (17 solo, 3 assists 16  (13 solo, 3 assists 15  (10 solo, 5 assists 16  (11 solo, 5 assists 
  Tackles for loss                            4.0                     5.0                     2.0                     4.0                     
  Forced fumbles / recoveries                 1 / 1                   1 / 0                   1 / 0                   1 / 0                   
  Missed tackles                              0 of 20 attempts  (0%;  1 of 17 attempts  (6%;  1 of 16 attempts  (6%;  1 of 17 attempts  (6%;  
  Run-fit wins (gap reps)                     32/91  (35%)            22/91  (24%)            21/80  (26%)            20/87  (23%)            
  Run stops (3 yards or less after your fit)  17.0                    13.0                    9.0                     11.0                    
  Coverage snaps / targets                    86 / 12                 102 / 18                76 / 15                 90 / 12                 
  Completions / yards allowed                 8 / 100                 11 / 96                 11 / 139                7 / 51                  
  Yards per coverage snap                     1.16  (NFL: typical ~0. 0.94  (NFL: typical ~0. 1.83  (NFL: typical ~0. 0.57  (NFL: typical ~0. 
  Passes defended / interceptions             0 / 0                   2 / 1                   3 / 0                   2 / 1                   
  Incomplete: QB missed / dropped             4 / 0                   4 / 0                   2 / 0                   3 / 0                   
  QB pressures / sacks                        0 / 1.0                 0 / 1.0                 1 / 0.0                 1 / 2.0                 
  Pressure rate (blitz reps won)              0/32  (0%)              0/33  (0%)              1/29  (3%)              1/37  (3%)              
  Forced fumbles from big hits                0.0                     0.0                     0.0                     0.0                     
  Big hits (ball knocked loose)               0.0                     0.0                     1.0                     0.0                     
  Opponent rushing while on field             96-373 (3.9 ypc)        94-430 (4.6 ypc)        93-446 (4.8 ypc)        93-499 (5.4 ypc)        
  Key reads: best chosen (read right)         187 of 252  (175)       0 of 262  (171)         80 of 219  (137)        0 of 252  (163)         
  Run-stuff meter from your play              net -0.9  (peak +3.0, l net -5.8  (peak +2.4, l net -4.6  (peak +2.9, l net -6.4  (peak +2.3, l 
  Defense momentum from your play             net -19.8  (peak +4.5,  net -27.7  (peak +4.7,  net -24.6  (peak +4.6,  net -23.7  (peak +5.8,  
  Average stamina                             81%                     81%                     81%                     82%                     
  Lowest stamina                              51%                     50%                     50%                     51%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 65.8 +-1.5              60.4 +-1.2              65.5 +-1.3              61.6 +-1.1              
  coverage grade (per game mean)              60.0 +-1.1              57.3 +-1.2              57.5 +-1.2              57.5 +-1.3              
  run grade (per game mean)                   68.7 +-2.0              62.9 +-1.7              69.4 +-1.7              64.7 +-1.6              
  blitz grade (per game mean)                 60.9 +-2.3              55.9 +-1.7              60.0 +-2.1              55.9 +-1.8              
  rating vs coach (paired)                    -                       -5.4 +-1.6              -0.3 +-1.7              -4.1 +-1.5              
  team points against (total)                 819                     870                     833                     886                     
  Snaps played                                2166                    2256                    1972                    2234                    
  Tackles                                     199  (140 solo, 59 assi 216  (139 solo, 77 assi 189  (121 solo, 68 assi 214  (141 solo, 73 assi 
  Tackles for loss                            30.5                    24.5                    24.5                    21.0                    
  Forced fumbles / recoveries                 2 / 5                   3 / 5                   2 / 3                   2 / 3                   
  Missed tackles                              9 of 208 attempts  (4%; 10 of 226 attempts  (4% 11 of 200 attempts  (6% 6 of 220 attempts  (3%; 
  Run-fit wins (gap reps)                     250/780  (32%)          228/873  (26%)          270/762  (35%)          224/867  (26%)          
  Run stops (3 yards or less after your fit)  139.0                   126.0                   155.0                   123.0                   
  Coverage snaps / targets                    633 / 95                647 / 123               589 / 103               641 / 119               
  Completions / yards allowed                 64 / 685                94 / 877                75 / 761                89 / 798                
  Yards per coverage snap                     1.08  (NFL: typical ~0. 1.36  (NFL: typical ~0. 1.29  (NFL: typical ~0. 1.24  (NFL: typical ~0. 
  Passes defended / interceptions             12 / 0                  12 / 0                  11 / 0                  12 / 0                  
  Incomplete: QB missed / dropped             16 / 3                  13 / 2                  12 / 5                  14 / 2                  
  QB pressures / sacks                        18 / 9.0                8 / 3.0                 11 / 4.0                8 / 2.0                 
  Pressure rate (blitz reps won)              18/240  (8%)            8/230  (3%)             11/184  (6%)            8/237  (3%)             
  Forced fumbles from big hits                0.0                     0.0                     0.0                     0.0                     
  Big hits (ball knocked loose)               1.0                     1.0                     2.0                     1.0                     
  Opponent rushing while on field             813-3286 (4.0 ypc)      927-3878 (4.2 ypc)      797-3109 (3.9 ypc)      907-3842 (4.2 ypc)      
  Key reads: best chosen (read right)         1346 of 1982  (1255)    0 of 2049  (1350)       764 of 1812  (1218)     0 of 2032  (1337)       
  Run-stuff meter from your play              net -16.8  (peak +23.0, net -51.1  (peak +20.5, net -10.0  (peak +22.5, net -48.7  (peak +20.0, 
  Defense momentum from your play             net -155.2  (peak +38.2 net -219.9  (peak +32.8 net -166.0  (peak +36.8 net -209.7  (peak +33.4 
  Average stamina                             81%                     81%                     80%                     81%                     
  Lowest stamina                              50%                     42%                     44%                     41%                     
```

## LB_L

### 5 games per block
```

LB LB_L as Leo Chenal LB (LB): overall 75.0 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 2-3, points 106 for / 107 against)
  GAME RATING (his grade): mean 68.7  (+-1.9)  per game [64, 74, 72, 65, 68]
    coverage        mean 66.0
    run             mean 70.2
    blitz           mean 65.4
  average energy 86.5, lowest 54
  Snaps played                                   234
  Tackles                                        30  (23 solo, 7 assists)
  Tackles for loss                               0.5
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 8 of 38 attempts  (21%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        13/31  (42%)
  Run stops (3 yards or less after your fit)     5.0
  Coverage snaps / targets                       88 / 19
  Completions / yards allowed                    13 / 98
  Yards per coverage snap                        1.11  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                0 / 0
  Incomplete: QB missed / dropped                5 / 0
  QB pressures / sacks                           2 / 0.0
  Pressure rate (blitz reps won)                 2/14  (14%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent rushing while on field                90-379 (4.2 ypc)
  Key reads: best chosen (read right)            113 of 181  (109)
  Run-stuff meter from your play                 net +10.8  (peak +3.6, low -1.6)
  Defense momentum from your play                net +11.5  (peak +5.9, low -4.3)
  Average stamina                                87%
  Lowest stamina                                 54%
  choices used: attack 67, drop 114, take_on 30, slip 1, collision 74, wrap 53, speed 11, bull 3

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 0-5, points 98 for / 124 against)
  GAME RATING (his grade): mean 60.9  (+-4.2)  per game [63, 65, 66, 44, 66]
    coverage        mean 60.4
    run             mean 59.1
    blitz           mean 81.4
  average energy 87.3, lowest 57
  Snaps played                                   248
  Tackles                                        41  (34 solo, 7 assists)
  Tackles for loss                               1.0
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 12 of 53 attempts  (23%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        8/30  (27%)
  Run stops (3 yards or less after your fit)     3.0
  Coverage snaps / targets                       108 / 31
  Completions / yards allowed                    24 / 174
  Yards per coverage snap                        1.61  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                0 / 0
  Incomplete: QB missed / dropped                5 / 2
  QB pressures / sacks                           4 / 1.0
  Pressure rate (blitz reps won)                 4/12  (33%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent rushing while on field                97-431 (4.4 ypc)
  Key reads: best chosen (read right)            0 of 202  (126)
  Run-stuff meter from your play                 net +2.2  (peak +2.7, low -2.1)
  Defense momentum from your play                net -4.0  (peak +4.4, low -4.9)
  Average stamina                                87%
  Lowest stamina                                 57%
  choices used: standard 202, standard 30, wrap 64, drop 90, balanced 12

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 3-2, points 104 for / 106 against)
  GAME RATING (his grade): mean 68.9  (+-2.9)  per game [68, 74, 76, 59, 67]
    coverage        mean 63.5
    run             mean 76.7
    blitz           mean 58.0
  average energy 83.4, lowest 44
  Snaps played                                   219
  Tackles                                        38  (30 solo, 8 assists)
  Tackles for loss                               0.5
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 6 of 44 attempts  (14%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        18/34  (53%)
  Run stops (3 yards or less after your fit)     6.0
  Coverage snaps / targets                       95 / 26
  Completions / yards allowed                    15 / 128
  Yards per coverage snap                        1.35  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                1 / 0
  Incomplete: QB missed / dropped                7 / 3
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 0/12  (0%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent rushing while on field                80-403 (5.0 ypc)
  Key reads: best chosen (read right)            83 of 176  (121)
  Run-stuff meter from your play                 net +9.8  (peak +3.5, low -2.0)
  Defense momentum from your play                net +1.7  (peak +5.7, low -5.2)
  Average stamina                                83%
  Lowest stamina                                 44%
  choices used: attack 176, take_on 34, collision 81, hit 40, spin 12

================================================================================================
BLOCK: BALANCED  (5 games: 1-4, points 103 for / 125 against)
  GAME RATING (his grade): mean 63.5  (+-2.0)  per game [68, 62, 62, 57, 67]
    coverage        mean 63.0
    run             mean 63.6
    blitz           mean 65.1
  average energy 87.8, lowest 53
  Snaps played                                   220
  Tackles                                        31  (23 solo, 8 assists)
  Tackles for loss                               1.0
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 13 of 44 attempts  (30%; NFL: typical ~12%, best ~5%)
  Run-fit wins (gap reps)                        13/39  (33%)
  Run stops (3 yards or less after your fit)     7.0
  Coverage snaps / targets                       82 / 20
  Completions / yards allowed                    15 / 99
  Yards per coverage snap                        1.21  (NFL: typical ~0.9, best ~0.4)
  Passes defended / interceptions                0 / 0
  Incomplete: QB missed / dropped                4 / 1
  QB pressures / sacks                           1 / 0.0
  Pressure rate (blitz reps won)                 1/9  (11%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent rushing while on field                94-432 (4.6 ypc)
  Key reads: best chosen (read right)            0 of 177  (115)
  Run-stuff meter from your play                 net +1.5  (peak +2.4, low -2.3)
  Defense momentum from your play                net -2.1  (peak +4.3, low -4.8)
  Average stamina                                88%
  Lowest stamina                                 53%
  choices used: standard 177, standard 39, standard 53, standard 70, balanced 9

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 68.7 +-1.9              60.9 +-4.2              68.9 +-2.9              63.5 +-2.0              
  coverage grade (per game mean)              66.0 +-1.2              60.4 +-4.5              63.5 +-3.6              63.0 +-2.8              
  run grade (per game mean)                   70.2 +-4.3              59.1 +-8.2              76.7 +-7.8              63.6 +-4.2              
  blitz grade (per game mean)                 65.4 +-8.5              81.4 +-5.3              58.0 +-1.8              65.1 +-5.0              
  rating vs coach (paired)                    -                       -7.7 +-3.6              +0.2 +-1.7              -5.1 +-3.0              
  team points against (total)                 107                     124                     106                     125                     
  Snaps played                                234                     248                     219                     220                     
  Tackles                                     30  (23 solo, 7 assists 41  (34 solo, 7 assists 38  (30 solo, 8 assists 31  (23 solo, 8 assists 
  Tackles for loss                            0.5                     1.0                     0.5                     1.0                     
  Forced fumbles / recoveries                 0 / 0                   0 / 0                   0 / 0                   0 / 0                   
  Missed tackles                              8 of 38 attempts  (21%; 12 of 53 attempts  (23% 6 of 44 attempts  (14%; 13 of 44 attempts  (30% 
  Run-fit wins (gap reps)                     13/31  (42%)            8/30  (27%)             18/34  (53%)            13/39  (33%)            
  Run stops (3 yards or less after your fit)  5.0                     3.0                     6.0                     7.0                     
  Coverage snaps / targets                    88 / 19                 108 / 31                95 / 26                 82 / 20                 
  Completions / yards allowed                 13 / 98                 24 / 174                15 / 128                15 / 99                 
  Yards per coverage snap                     1.11  (NFL: typical ~0. 1.61  (NFL: typical ~0. 1.35  (NFL: typical ~0. 1.21  (NFL: typical ~0. 
  Passes defended / interceptions             0 / 0                   0 / 0                   1 / 0                   0 / 0                   
  Incomplete: QB missed / dropped             5 / 0                   5 / 2                   7 / 3                   4 / 1                   
  QB pressures / sacks                        2 / 0.0                 4 / 1.0                 0 / 0.0                 1 / 0.0                 
  Pressure rate (blitz reps won)              2/14  (14%)             4/12  (33%)             0/12  (0%)              1/9  (11%)              
  Forced fumbles from big hits                0.0                     0.0                     0.0                     0.0                     
  Big hits (ball knocked loose)               0.0                     0.0                     0.0                     0.0                     
  Opponent rushing while on field             90-379 (4.2 ypc)        97-431 (4.4 ypc)        80-403 (5.0 ypc)        94-432 (4.6 ypc)        
  Key reads: best chosen (read right)         113 of 181  (109)       0 of 202  (126)         83 of 176  (121)        0 of 177  (115)         
  Run-stuff meter from your play              net +10.8  (peak +3.6,  net +2.2  (peak +2.7, l net +9.8  (peak +3.5, l net +1.5  (peak +2.4, l 
  Defense momentum from your play             net +11.5  (peak +5.9,  net -4.0  (peak +4.4, l net +1.7  (peak +5.7, l net -2.1  (peak +4.3, l 
  Average stamina                             87%                     87%                     83%                     88%                     
  Lowest stamina                              54%                     57%                     44%                     53%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 71.1 +-1.3              66.2 +-1.6              70.4 +-1.4              69.2 +-1.4              
  coverage grade (per game mean)              65.4 +-1.6              61.0 +-1.3              61.7 +-1.5              64.6 +-1.3              
  run grade (per game mean)                   77.8 +-2.4              73.2 +-2.7              81.7 +-2.6              75.9 +-2.2              
  blitz grade (per game mean)                 69.1 +-2.5              63.3 +-1.9              60.7 +-1.4              65.0 +-2.3              
  rating vs coach (paired)                    -                       -5.0 +-1.8              -0.7 +-1.6              -1.9 +-1.5              
  team points against (total)                 698                     802                     695                     801                     
  Snaps played                                1833                    1985                    1778                    1963                    
  Tackles                                     309  (233 solo, 76 assi 372  (289 solo, 83 assi 317  (238 solo, 79 assi 344  (247 solo, 97 assi 
  Tackles for loss                            17.0                    16.0                    17.5                    15.0                    
  Forced fumbles / recoveries                 2 / 1                   1 / 0                   3 / 2                   3 / 3                   
  Missed tackles                              66 of 375 attempts  (18 95 of 467 attempts  (20 79 of 396 attempts  (20 74 of 418 attempts  (18 
  Run-fit wins (gap reps)                     117/225  (52%)          107/232  (46%)          137/212  (65%)          115/256  (45%)          
  Run stops (3 yards or less after your fit)  61.0                    63.0                    82.0                    63.0                    
  Coverage snaps / targets                    773 / 190               830 / 219               762 / 188               838 / 204               
  Completions / yards allowed                 128 / 1093              157 / 1385              129 / 1129              135 / 974               
  Yards per coverage snap                     1.41  (NFL: typical ~0. 1.67  (NFL: typical ~0. 1.48  (NFL: typical ~0. 1.16  (NFL: typical ~0. 
  Passes defended / interceptions             13 / 2                  9 / 1                   13 / 2                  11 / 1                  
  Incomplete: QB missed / dropped             39 / 7                  43 / 7                  35 / 8                  50 / 6                  
  QB pressures / sacks                        18 / 1.0                9 / 1.0                 5 / 0.0                 11 / 0.0                
  Pressure rate (blitz reps won)              18/120  (15%)           9/109  (8%)             5/107  (5%)             11/108  (10%)           
  Forced fumbles from big hits                0.0                     0.0                     3.0                     0.0                     
  Big hits (ball knocked loose)               2.0                     3.0                     2.0                     0.0                     
  Opponent rushing while on field             701-2575 (3.7 ypc)      804-3123 (3.9 ypc)      689-2403 (3.5 ypc)      778-3154 (4.1 ypc)      
  Key reads: best chosen (read right)         1012 of 1491  (971)     0 of 1629  (1056)       709 of 1453  (926)      0 of 1598  (1033)       
  Run-stuff meter from your play              net +82.1  (peak +26.4, net +77.4  (peak +29.6, net +82.0  (peak +28.6, net +68.6  (peak +28.3, 
  Defense momentum from your play             net +75.6  (peak +50.5, net +37.9  (peak +47.0, net +49.7  (peak +47.7, net +47.7  (peak +48.9, 
  Average stamina                             87%                     87%                     85%                     88%                     
  Lowest stamina                              45%                     45%                     38%                     51%                     
```

## CB_L

### 5 games per block
```

CB CB_L as Trent McDuffie DB (CB): overall 88.1 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 3-2, points 124 for / 118 against)
  GAME RATING (his grade): mean 54.0  (+-4.0)  per game [64, 43, 55, 47, 61]
    coverage        mean 56.1
    support         mean 51.2
  average energy 80.5, lowest 45
  Snaps played                                   290
  Coverage snaps / targets                       207 / 38
  Completion % allowed                           71%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  416  (7 TD)
  Yards per coverage snap                        2.01  (NFL: typical ~0.9)
  Passes defended / interceptions                6 / 0
  Incomplete: QB missed / dropped                5 / 0
  Explosive plays allowed                        8.0
  Pass interference flags                        0.0
  Coverage reps won                              87/207  (42%)
  Run-support reps won                           43/117  (37%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 0/1  (0%)
  Tackles                                        22  (16 solo, 6 assists)
  Missed tackles                                 7.0
  Forced fumbles / recoveries                    0 / 0
  Opponent passing while on field                165 att, 1359 yds
  Route reads: best break chosen (read right)    136 of 174  (136)
  Target avoidance from your play                net -31.9  (peak +3.5, low -8.1)
  Defense momentum from your play                net -20.8  (peak +3.9, low -7.8)
  Average stamina                                81%
  Lowest stamina                                 45%
  choices used: spill 108, sink 51, click 74, squat 8, mirror 44, over_top 78, jump 52, disciplined 174, bail 11, trail 26, press 4, bull 1

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 2-3, points 135 for / 113 against)
  GAME RATING (his grade): mean 54.1  (+-4.9)  per game [47, 40, 69, 56, 58]
    coverage        mean 55.7
    support         mean 47.9
  average energy 83.8, lowest 44
  Snaps played                                   290
  Coverage snaps / targets                       210 / 44
  Completion % allowed                           68%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  421  (4 TD)
  Yards per coverage snap                        2.00  (NFL: typical ~0.9)
  Passes defended / interceptions                2 / 1
  Incomplete: QB missed / dropped                9 / 2
  Explosive plays allowed                        5.0
  Pass interference flags                        0.0
  Coverage reps won                              86/210  (41%)
  Run-support reps won                           37/111  (33%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 0/1  (0%)
  Tackles                                        22  (11 solo, 11 assists)
  Missed tackles                                 5.0
  Forced fumbles / recoveries                    0 / 0
  Opponent passing while on field                171 att, 1288 yds
  Route reads: best break chosen (read right)    0 of 179  (145)
  Target avoidance from your play                net -31.8  (peak +3.2, low -8.9)
  Defense momentum from your play                net -19.6  (peak +4.5, low -7.7)
  Average stamina                                84%
  Lowest stamina                                 44%
  choices used: contain 106, standard 56, standard 179, safe 179, standard 123, balanced 1

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 2-3, points 116 for / 115 against)
  GAME RATING (his grade): mean 48.2  (+-1.6)  per game [44, 54, 48, 49, 46]
    coverage        mean 49.6
    support         mean 45.3
  average energy 77.9, lowest 45
  Snaps played                                   284
  Coverage snaps / targets                       200 / 44
  Completion % allowed                           70%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  660  (3 TD)
  Yards per coverage snap                        3.30  (NFL: typical ~0.9)
  Passes defended / interceptions                3 / 0
  Incomplete: QB missed / dropped                7 / 0
  Explosive plays allowed                        14.0
  Pass interference flags                        3.0
  Coverage reps won                              76/200  (38%)
  Run-support reps won                           34/113  (30%)
  QB pressures / sacks                           1 / 0.0
  Pressure rate (blitz reps won)                 1/4  (25%)
  Tackles                                        20  (12 solo, 8 assists)
  Missed tackles                                 5.0
  Forced fumbles / recoveries                    0 / 0
  Opponent passing while on field                153 att, 1335 yds
  Route reads: best break chosen (read right)    54 of 164  (128)
  Target avoidance from your play                net -39.1  (peak +3.4, low -8.8)
  Defense momentum from your play                net -29.8  (peak +3.9, low -8.3)
  Average stamina                                78%
  Lowest stamina                                 45%
  choices used: spill 107, click 118, jump 164, gamble 164, press 46, spin 4

================================================================================================
BLOCK: BALANCED  (5 games: 3-2, points 128 for / 128 against)
  GAME RATING (his grade): mean 57.0  (+-5.5)  per game [58, 39, 74, 57, 56]
    coverage        mean 59.9
    support         mean 46.9
  average energy 81.7, lowest 45
  Snaps played                                   313
  Coverage snaps / targets                       227 / 53
  Completion % allowed                           62%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  450  (2 TD)
  Yards per coverage snap                        1.98  (NFL: typical ~0.9)
  Passes defended / interceptions                5 / 0
  Incomplete: QB missed / dropped                13 / 2
  Explosive plays allowed                        3.0
  Pass interference flags                        0.0
  Coverage reps won                              84/227  (37%)
  Run-support reps won                           34/101  (34%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 0/4  (0%)
  Tackles                                        15  (8 solo, 7 assists)
  Missed tackles                                 9.0
  Forced fumbles / recoveries                    0 / 0
  Opponent passing while on field                190 att, 1478 yds
  Route reads: best break chosen (read right)    0 of 196  (161)
  Target avoidance from your play                net -34.0  (peak +3.1, low -8.6)
  Defense momentum from your play                net -19.9  (peak +3.8, low -7.5)
  Average stamina                                82%
  Lowest stamina                                 45%
  choices used: standard 94, standard 47, standard 196, disciplined 196, standard 149, balanced 4

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 54.0 +-4.0              54.1 +-4.9              48.2 +-1.6              57.0 +-5.5              
  coverage grade (per game mean)              56.1 +-6.2              55.7 +-5.3              49.6 +-1.6              59.9 +-5.9              
  support grade (per game mean)               51.2 +-5.1              47.9 +-5.4              45.3 +-3.1              46.9 +-5.4              
  rating vs coach (paired)                    -                       +0.1 +-5.4              -5.8 +-5.6              +3.0 +-5.0              
  team points against (total)                 118                     113                     115                     128                     
  Snaps played                                290                     290                     284                     313                     
  Coverage snaps / targets                    207 / 38                210 / 44                200 / 44                227 / 53                
  Completion % allowed                        71%  (NFL: typical ~60- 68%  (NFL: typical ~60- 70%  (NFL: typical ~60- 62%  (NFL: typical ~60- 
  Yards allowed                               416  (7 TD)             421  (4 TD)             660  (3 TD)             450  (2 TD)             
  Yards per coverage snap                     2.01  (NFL: typical ~0. 2.00  (NFL: typical ~0. 3.30  (NFL: typical ~0. 1.98  (NFL: typical ~0. 
  Passes defended / interceptions             6 / 0                   2 / 1                   3 / 0                   5 / 0                   
  Incomplete: QB missed / dropped             5 / 0                   9 / 2                   7 / 0                   13 / 2                  
  Explosive plays allowed                     8.0                     5.0                     14.0                    3.0                     
  Pass interference flags                     0.0                     0.0                     3.0                     0.0                     
  Coverage reps won                           87/207  (42%)           86/210  (41%)           76/200  (38%)           84/227  (37%)           
  Run-support reps won                        43/117  (37%)           37/111  (33%)           34/113  (30%)           34/101  (34%)           
  QB pressures / sacks                        0 / 0.0                 0 / 0.0                 1 / 0.0                 0 / 0.0                 
  Pressure rate (blitz reps won)              0/1  (0%)               0/1  (0%)               1/4  (25%)              0/4  (0%)               
  Tackles                                     22  (16 solo, 6 assists 22  (11 solo, 11 assist 20  (12 solo, 8 assists 15  (8 solo, 7 assists) 
  Missed tackles                              7.0                     5.0                     5.0                     9.0                     
  Forced fumbles / recoveries                 0 / 0                   0 / 0                   0 / 0                   0 / 0                   
  Opponent passing while on field             165 att, 1359 yds       171 att, 1288 yds       153 att, 1335 yds       190 att, 1478 yds       
  Route reads: best break chosen (read right) 136 of 174  (136)       0 of 179  (145)         54 of 164  (128)        0 of 196  (161)         
  Target avoidance from your play             net -31.9  (peak +3.5,  net -31.8  (peak +3.2,  net -39.1  (peak +3.4,  net -34.0  (peak +3.1,  
  Defense momentum from your play             net -20.8  (peak +3.9,  net -19.6  (peak +4.5,  net -29.8  (peak +3.9,  net -19.9  (peak +3.8,  
  Average stamina                             81%                     84%                     78%                     82%                     
  Lowest stamina                              45%                     44%                     45%                     45%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 58.4 +-1.3              54.3 +-1.2              56.3 +-1.3              54.8 +-1.2              
  coverage grade (per game mean)              59.3 +-1.6              54.1 +-1.5              56.6 +-1.7              55.1 +-1.4              
  support grade (per game mean)               56.6 +-1.8              54.8 +-1.7              56.0 +-1.6              53.8 +-1.5              
  rating vs coach (paired)                    -                       -4.1 +-1.6              -2.1 +-1.6              -3.6 +-1.4              
  team points against (total)                 820                     797                     933                     911                     
  Snaps played                                2275                    2480                    2226                    2444                    
  Coverage snaps / targets                    1437 / 294              1632 / 376              1410 / 325              1534 / 383              
  Completion % allowed                        65%  (NFL: typical ~60- 69%  (NFL: typical ~60- 65%  (NFL: typical ~60- 68%  (NFL: typical ~60- 
  Yards allowed                               3239  (19 TD)           3825  (27 TD)           3804  (31 TD)           4228  (24 TD)           
  Yards per coverage snap                     2.25  (NFL: typical ~0. 2.34  (NFL: typical ~0. 2.70  (NFL: typical ~0. 2.76  (NFL: typical ~0. 
  Passes defended / interceptions             30 / 2                  44 / 3                  36 / 15                 43 / 8                  
  Incomplete: QB missed / dropped             61 / 8                  59 / 9                  43 / 2                  67 / 3                  
  Explosive plays allowed                     45.0                    28.0                    77.0                    58.0                    
  Pass interference flags                     0.0                     0.0                     16.0                    0.0                     
  Coverage reps won                           640/1437  (45%)         560/1632  (34%)         513/1410  (36%)         557/1534  (36%)         
  Run-support reps won                        429/956  (45%)          423/997  (42%)          398/908  (44%)          430/1040  (41%)         
  QB pressures / sacks                        1 / 0.0                 0 / 0.0                 2 / 1.0                 2 / 1.0                 
  Pressure rate (blitz reps won)              1/18  (6%)              0/25  (0%)              2/23  (9%)              2/27  (7%)              
  Tackles                                     173  (120 solo, 53 assi 216  (166 solo, 50 assi 178  (130 solo, 48 assi 228  (168 solo, 60 assi 
  Missed tackles                              43.0                    53.0                    49.0                    53.0                    
  Forced fumbles / recoveries                 0 / 0                   1 / 0                   0 / 0                   0 / 0                   
  Opponent passing while on field             1212 att, 9141 yds      1377 att, 10292 yds     1175 att, 9773 yds      1283 att, 10580 yds     
  Route reads: best break chosen (read right) 1008 of 1266  (1012)    0 of 1440  (1137)       478 of 1255  (993)      0 of 1352  (1057)       
  Target avoidance from your play             net -164.5  (peak +32.1 net -288.7  (peak +25.7 net -259.2  (peak +25.8 net -274.2  (peak +27.4 
  Defense momentum from your play             net -84.4  (peak +38.2, net -188.1  (peak +30.9 net -179.7  (peak +33.1 net -169.3  (peak +35.6 
  Average stamina                             79%                     83%                     78%                     81%                     
  Lowest stamina                              45%                     44%                     45%                     38%                     
```

## CB_R

### 5 games per block
```

CB CB_R as Jaylen Watson DB (CB): overall 77.3 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 4-1, points 125 for / 87 against)
  GAME RATING (his grade): mean 64.7  (+-4.2)  per game [59, 64, 53, 71, 76]
    coverage        mean 63.2
    support         mean 67.8
  average energy 79.8, lowest 45
  Snaps played                                   290
  Coverage snaps / targets                       185 / 25
  Completion % allowed                           72%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  258  (0 TD)
  Yards per coverage snap                        1.39  (NFL: typical ~0.9)
  Passes defended / interceptions                2 / 1
  Incomplete: QB missed / dropped                4 / 0
  Explosive plays allowed                        2.0
  Pass interference flags                        0.0
  Coverage reps won                              90/185  (49%)
  Run-support reps won                           67/117  (57%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 n/a
  Tackles                                        20  (16 solo, 4 assists)
  Missed tackles                                 2.0
  Forced fumbles / recoveries                    0 / 0
  Opponent passing while on field                153 att, 1132 yds
  Route reads: best break chosen (read right)    118 of 161  (119)
  Target avoidance from your play                net -7.7  (peak +5.1, low -6.2)
  Defense momentum from your play                net +0.8  (peak +5.7, low -5.5)
  Average stamina                                80%
  Lowest stamina                                 45%
  choices used: spill 115, trail 22, press 26, bail 6, mirror 57, over_top 61, jump 43, disciplined 161, click 40, squat 53, sink 14

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 3-2, points 101 for / 137 against)
  GAME RATING (his grade): mean 57.6  (+-2.9)  per game [56, 51, 59, 68, 55]
    coverage        mean 54.5
    support         mean 66.3
  average energy 81.5, lowest 46
  Snaps played                                   292
  Coverage snaps / targets                       215 / 36
  Completion % allowed                           81%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  364  (3 TD)
  Yards per coverage snap                        1.69  (NFL: typical ~0.9)
  Passes defended / interceptions                2 / 1
  Incomplete: QB missed / dropped                5 / 0
  Explosive plays allowed                        4.0
  Pass interference flags                        0.0
  Coverage reps won                              78/215  (36%)
  Run-support reps won                           63/116  (54%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 n/a
  Tackles                                        24  (17 solo, 7 assists)
  Missed tackles                                 2.0
  Forced fumbles / recoveries                    2 / 0
  Opponent passing while on field                164 att, 1356 yds
  Route reads: best break chosen (read right)    0 of 176  (123)
  Target avoidance from your play                net -30.6  (peak +4.0, low -7.5)
  Defense momentum from your play                net -19.6  (peak +5.8, low -7.0)
  Average stamina                                82%
  Lowest stamina                                 46%
  choices used: contain 114, standard 58, standard 176, safe 176, standard 118

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 4-1, points 127 for / 107 against)
  GAME RATING (his grade): mean 59.8  (+-1.3)  per game [60, 63, 56, 61, 59]
    coverage        mean 59.8
    support         mean 59.6
  average energy 79.3, lowest 45
  Snaps played                                   278
  Coverage snaps / targets                       198 / 30
  Completion % allowed                           63%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  299  (3 TD)
  Yards per coverage snap                        1.51  (NFL: typical ~0.9)
  Passes defended / interceptions                4 / 1
  Incomplete: QB missed / dropped                4 / 1
  Explosive plays allowed                        6.0
  Pass interference flags                        1.0
  Coverage reps won                              74/198  (37%)
  Run-support reps won                           55/113  (49%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 n/a
  Tackles                                        18  (13 solo, 5 assists)
  Missed tackles                                 3.0
  Forced fumbles / recoveries                    1 / 0
  Opponent passing while on field                154 att, 1143 yds
  Route reads: best break chosen (read right)    45 of 166  (129)
  Target avoidance from your play                net -24.7  (peak +4.3, low -7.5)
  Defense momentum from your play                net -13.1  (peak +4.6, low -6.7)
  Average stamina                                79%
  Lowest stamina                                 45%
  choices used: spill 111, press 41, jump 166, gamble 166, click 125

================================================================================================
BLOCK: BALANCED  (5 games: 5-0, points 107 for / 46 against)
  GAME RATING (his grade): mean 70.7  (+-2.2)  per game [67, 67, 79, 72, 69]
    coverage        mean 70.8
    support         mean 67.3
  average energy 84.8, lowest 47
  Snaps played                                   279
  Coverage snaps / targets                       211 / 38
  Completion % allowed                           50%  (NFL: typical ~60-65%, best ~50%)
  Yards allowed                                  244  (1 TD)
  Yards per coverage snap                        1.16  (NFL: typical ~0.9)
  Passes defended / interceptions                4 / 4
  Incomplete: QB missed / dropped                10 / 0
  Explosive plays allowed                        2.0
  Pass interference flags                        0.0
  Coverage reps won                              85/211  (40%)
  Run-support reps won                           62/107  (58%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 n/a
  Tackles                                        19  (14 solo, 5 assists)
  Missed tackles                                 2.0
  Forced fumbles / recoveries                    0 / 0
  Opponent passing while on field                162 att, 1001 yds
  Route reads: best break chosen (read right)    0 of 169  (122)
  Target avoidance from your play                net -15.0  (peak +4.1, low -7.3)
  Defense momentum from your play                net -1.4  (peak +5.7, low -6.5)
  Average stamina                                85%
  Lowest stamina                                 47%
  choices used: standard 105, standard 44, standard 169, disciplined 169, standard 125

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 64.7 +-4.2              57.6 +-2.9              59.8 +-1.3              70.7 +-2.2              
  coverage grade (per game mean)              63.2 +-4.3              54.5 +-4.9              59.8 +-0.9              70.8 +-3.6              
  support grade (per game mean)               67.8 +-6.2              66.3 +-4.5              59.6 +-3.3              67.3 +-3.8              
  rating vs coach (paired)                    -                       -7.0 +-4.7              -4.9 +-3.9              +6.0 +-5.6              
  team points against (total)                 87                      137                     107                     46                      
  Snaps played                                290                     292                     278                     279                     
  Coverage snaps / targets                    185 / 25                215 / 36                198 / 30                211 / 38                
  Completion % allowed                        72%  (NFL: typical ~60- 81%  (NFL: typical ~60- 63%  (NFL: typical ~60- 50%  (NFL: typical ~60- 
  Yards allowed                               258  (0 TD)             364  (3 TD)             299  (3 TD)             244  (1 TD)             
  Yards per coverage snap                     1.39  (NFL: typical ~0. 1.69  (NFL: typical ~0. 1.51  (NFL: typical ~0. 1.16  (NFL: typical ~0. 
  Passes defended / interceptions             2 / 1                   2 / 1                   4 / 1                   4 / 4                   
  Incomplete: QB missed / dropped             4 / 0                   5 / 0                   4 / 1                   10 / 0                  
  Explosive plays allowed                     2.0                     4.0                     6.0                     2.0                     
  Pass interference flags                     0.0                     0.0                     1.0                     0.0                     
  Coverage reps won                           90/185  (49%)           78/215  (36%)           74/198  (37%)           85/211  (40%)           
  Run-support reps won                        67/117  (57%)           63/116  (54%)           55/113  (49%)           62/107  (58%)           
  QB pressures / sacks                        0 / 0.0                 0 / 0.0                 0 / 0.0                 0 / 0.0                 
  Pressure rate (blitz reps won)              n/a                     n/a                     n/a                     n/a                     
  Tackles                                     20  (16 solo, 4 assists 24  (17 solo, 7 assists 18  (13 solo, 5 assists 19  (14 solo, 5 assists 
  Missed tackles                              2.0                     2.0                     3.0                     2.0                     
  Forced fumbles / recoveries                 0 / 0                   2 / 0                   1 / 0                   0 / 0                   
  Opponent passing while on field             153 att, 1132 yds       164 att, 1356 yds       154 att, 1143 yds       162 att, 1001 yds       
  Route reads: best break chosen (read right) 118 of 161  (119)       0 of 176  (123)         45 of 166  (129)        0 of 169  (122)         
  Target avoidance from your play             net -7.7  (peak +5.1, l net -30.6  (peak +4.0,  net -24.7  (peak +4.3,  net -15.0  (peak +4.1,  
  Defense momentum from your play             net +0.8  (peak +5.7, l net -19.6  (peak +5.8,  net -13.1  (peak +4.6,  net -1.4  (peak +5.7, l 
  Average stamina                             80%                     82%                     79%                     85%                     
  Lowest stamina                              45%                     46%                     45%                     47%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 66.1 +-1.5              62.3 +-1.3              59.6 +-1.3              64.5 +-1.2              
  coverage grade (per game mean)              64.9 +-1.8              61.6 +-1.8              57.8 +-1.8              63.9 +-1.4              
  support grade (per game mean)               69.3 +-1.7              64.7 +-1.6              65.3 +-1.7              65.9 +-1.7              
  rating vs coach (paired)                    -                       -3.7 +-1.7              -6.4 +-1.6              -1.6 +-1.6              
  team points against (total)                 818                     799                     900                     833                     
  Snaps played                                2353                    2449                    2188                    2439                    
  Coverage snaps / targets                    1754 / 240              1790 / 266              1586 / 264              1813 / 295              
  Completion % allowed                        63%  (NFL: typical ~60- 66%  (NFL: typical ~60- 61%  (NFL: typical ~60- 59%  (NFL: typical ~60- 
  Yards allowed                               2221  (9 TD)            2492  (15 TD)           2793  (16 TD)           2525  (19 TD)           
  Yards per coverage snap                     1.27  (NFL: typical ~0. 1.39  (NFL: typical ~0. 1.76  (NFL: typical ~0. 1.39  (NFL: typical ~0. 
  Passes defended / interceptions             29 / 3                  31 / 5                  36 / 3                  50 / 6                  
  Incomplete: QB missed / dropped             50 / 2                  55 / 1                  38 / 4                  57 / 5                  
  Explosive plays allowed                     22.0                    19.0                    54.0                    29.0                    
  Pass interference flags                     0.0                     0.0                     20.0                    0.0                     
  Coverage reps won                           786/1754  (45%)         665/1790  (37%)         547/1586  (34%)         692/1813  (38%)         
  Run-support reps won                        531/887  (60%)          505/934  (54%)          461/837  (55%)          542/971  (56%)          
  QB pressures / sacks                        0 / 0.0                 0 / 0.0                 0 / 0.0                 1 / 0.0                 
  Pressure rate (blitz reps won)              0/1  (0%)               0/1  (0%)               n/a                     1/2  (50%)              
  Tackles                                     147  (103 solo, 44 assi 154  (106 solo, 48 assi 142  (98 solo, 44 assis 150  (107 solo, 43 assi 
  Missed tackles                              22.0                    33.0                    34.0                    24.0                    
  Forced fumbles / recoveries                 1 / 1                   0 / 0                   0 / 0                   0 / 0                   
  Opponent passing while on field             1359 att, 9894 yds      1390 att, 9696 yds      1209 att, 9594 yds      1367 att, 10069 yds     
  Route reads: best break chosen (read right) 1121 of 1456  (1130)    0 of 1488  (1133)       409 of 1299  (1012)     0 of 1472  (1141)       
  Target avoidance from your play             net -67.4  (peak +36.5, net -198.1  (peak +32.2 net -187.0  (peak +29.3 net -159.0  (peak +32.2 
  Defense momentum from your play             net +1.0  (peak +39.3,  net -104.3  (peak +38.8 net -126.4  (peak +33.1 net -65.3  (peak +39.7, 
  Average stamina                             80%                     83%                     78%                     82%                     
  Lowest stamina                              45%                     39%                     42%                     43%                     
```

## S_S

### 5 games per block
```

S S_S as Bryan Cook DB (S): overall 76.2 -> 75.0.  5 games per block, same 5 opponents and seeds in every block (team KC, seed 1).

================================================================================================
BLOCK: COACH  (5 games: 4-1, points 114 for / 74 against)
  GAME RATING (his grade): mean 73.8  (+-2.0)  per game [79, 78, 70, 73, 69]
    coverage        mean 75.5
    help            mean 72.5
    run             mean 72.5
  average energy 81.8, lowest 45
  Snaps played                                   295
  Deep-help reps won                             38/62  (61%)
  Coverage snaps / targets                       143 / 28
  Completions / yards allowed                    14 / 131
  Passes defended / interceptions                4 / 3
  Incomplete: QB missed / dropped                5 / 2
  Explosive plays allowed in coverage            1.0
  Explosive plays by the offense while on field  19.0
  Run-support reps won                           31/49  (63%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 0/3  (0%)
  Tackles                                        24  (15 solo, 9 assists)
  Tackles for loss                               1.0
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 19 of 43  (44%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent passing while on field                169 att, 1156 yds
  Opponent rushing while on field                100-396 (4.0 ypc)
  Reads: best chosen (read right)                99 of 286  (99)
  QB hesitation from your play                   net +15.1  (peak +6.9, low -3.9)
  Defense momentum from your play                net +16.6  (peak +9.0, low -4.2)
  Average stamina                                82%
  Lowest stamina                                 45%
  choices used: standard 166, break_early 3, stay_deep 7, fill 50, secure 50, click 12, squat 38, sink 17, mirror 33, over_top 28, jump 49, disciplined 110, press 12, trail 16, bail 15, middle 57, bracket 5, bull 3

================================================================================================
BLOCK: CONSERVATIVE  (5 games: 4-1, points 102 for / 69 against)
  GAME RATING (his grade): mean 73.7  (+-1.8)  per game [76, 73, 79, 69, 71]
    coverage        mean 73.5
    help            mean 67.6
    run             mean 76.7
  average energy 81.4, lowest 37
  Snaps played                                   295
  Deep-help reps won                             27/50  (54%)
  Coverage snaps / targets                       155 / 31
  Completions / yards allowed                    20 / 153
  Passes defended / interceptions                5 / 0
  Incomplete: QB missed / dropped                4 / 2
  Explosive plays allowed in coverage            0.0
  Explosive plays by the offense while on field  14.0
  Run-support reps won                           29/48  (60%)
  QB pressures / sacks                           1 / 0.0
  Pressure rate (blitz reps won)                 1/6  (17%)
  Tackles                                        32  (22 solo, 10 assists)
  Tackles for loss                               1.0
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 16 of 48  (33%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  1.0
  Opponent passing while on field                173 att, 1203 yds
  Opponent rushing while on field                101-341 (3.4 ypc)
  Reads: best chosen (read right)                6 of 289  (104)
  QB hesitation from your play                   net +10.8  (peak +5.5, low -4.2)
  Defense momentum from your play                net +11.7  (peak +6.4, low -4.5)
  Average stamina                                81%
  Lowest stamina                                 37%
  choices used: standard 163, stay_deep 7, leverage 48, secure 48, standard 41, standard 119, safe 119, middle 50, balanced 6, standard 78

================================================================================================
BLOCK: AGGRESSIVE  (5 games: 1-4, points 88 for / 124 against)
  GAME RATING (his grade): mean 63.8  (+-2.9)  per game [64, 67, 59, 56, 72]
    coverage        mean 64.4
    help            mean 61.6
    run             mean 63.3
  average energy 77.1, lowest 46
  Snaps played                                   291
  Deep-help reps won                             25/56  (45%)
  Coverage snaps / targets                       145 / 21
  Completions / yards allowed                    15 / 259
  Passes defended / interceptions                0 / 2
  Incomplete: QB missed / dropped                3 / 1
  Explosive plays allowed in coverage            5.0
  Explosive plays by the offense while on field  23.0
  Run-support reps won                           20/42  (48%)
  QB pressures / sacks                           0 / 0.0
  Pressure rate (blitz reps won)                 0/3  (0%)
  Tackles                                        23  (17 solo, 6 assists)
  Tackles for loss                               1.0
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 17 of 40  (43%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  0.0
  Opponent passing while on field                167 att, 1390 yds
  Opponent rushing while on field                104-496 (4.8 ypc)
  Reads: best chosen (read right)                63 of 290  (103)
  QB hesitation from your play                   net -7.1  (peak +4.8, low -7.7)
  Defense momentum from your play                net -5.1  (peak +5.3, low -8.4)
  Average stamina                                77%
  Lowest stamina                                 46%
  choices used: standard 167, break_early 5, fill 42, shot 42, press 42, jump 118, gamble 118, middle 54, rob 2, spin 1, click 76

================================================================================================
BLOCK: BALANCED  (5 games: 4-1, points 110 for / 83 against)
  GAME RATING (his grade): mean 70.8  (+-2.9)  per game [74, 73, 77, 60, 70]
    coverage        mean 72.3
    help            mean 67.4
    run             mean 70.0
  average energy 79.2, lowest 36
  Snaps played                                   304
  Deep-help reps won                             23/43  (53%)
  Coverage snaps / targets                       179 / 34
  Completions / yards allowed                    20 / 195
  Passes defended / interceptions                4 / 1
  Incomplete: QB missed / dropped                7 / 2
  Explosive plays allowed in coverage            1.0
  Explosive plays by the offense while on field  13.0
  Run-support reps won                           21/44  (48%)
  QB pressures / sacks                           1 / 0.0
  Pressure rate (blitz reps won)                 1/4  (25%)
  Tackles                                        31  (21 solo, 10 assists)
  Tackles for loss                               0.0
  Forced fumbles / recoveries                    0 / 0
  Missed tackles                                 15 of 46  (33%)
  Forced fumbles from big hits                   0.0
  Big hits (ball knocked loose)                  1.0
  Opponent passing while on field                179 att, 1167 yds
  Opponent rushing while on field                104-412 (4.0 ypc)
  Reads: best chosen (read right)                0 of 300  (107)
  QB hesitation from your play                   net +11.5  (peak +5.1, low -4.2)
  Defense momentum from your play                net +14.2  (peak +6.2, low -4.3)
  Average stamina                                79%
  Lowest stamina                                 36%
  choices used: standard 172, leverage 44, standard 44, standard 36, standard 128, disciplined 128, middle 43, balanced 4, standard 92

################################################################################################
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 73.8 +-2.0              73.7 +-1.8              63.8 +-2.9              70.8 +-2.9              
  coverage grade (per game mean)              75.5 +-2.6              73.5 +-4.5              64.4 +-4.7              72.3 +-4.8              
  help grade (per game mean)                  72.5 +-4.3              67.6 +-2.8              61.6 +-6.1              67.4 +-4.8              
  run grade (per game mean)                   72.5 +-3.4              76.7 +-4.2              63.3 +-5.6              70.0 +-4.6              
  rating vs coach (paired)                    -                       -0.1 +-2.7              -10.0 +-3.5             -3.0 +-3.4              
  team points against (total)                 74                      69                      124                     83                      
  Snaps played                                295                     295                     291                     304                     
  Deep-help reps won                          38/62  (61%)            27/50  (54%)            25/56  (45%)            23/43  (53%)            
  Coverage snaps / targets                    143 / 28                155 / 31                145 / 21                179 / 34                
  Completions / yards allowed                 14 / 131                20 / 153                15 / 259                20 / 195                
  Passes defended / interceptions             4 / 3                   5 / 0                   0 / 2                   4 / 1                   
  Incomplete: QB missed / dropped             5 / 2                   4 / 2                   3 / 1                   7 / 2                   
  Explosive plays allowed in coverage         1.0                     0.0                     5.0                     1.0                     
  Explosive plays by the offense while on field19.0                    14.0                    23.0                    13.0                    
  Run-support reps won                        31/49  (63%)            29/48  (60%)            20/42  (48%)            21/44  (48%)            
  QB pressures / sacks                        0 / 0.0                 1 / 0.0                 0 / 0.0                 1 / 0.0                 
  Pressure rate (blitz reps won)              0/3  (0%)               1/6  (17%)              0/3  (0%)               1/4  (25%)              
  Tackles                                     24  (15 solo, 9 assists 32  (22 solo, 10 assist 23  (17 solo, 6 assists 31  (21 solo, 10 assist 
  Tackles for loss                            1.0                     1.0                     1.0                     0.0                     
  Forced fumbles / recoveries                 0 / 0                   0 / 0                   0 / 0                   0 / 0                   
  Missed tackles                              19 of 43  (44%)         16 of 48  (33%)         17 of 40  (43%)         15 of 46  (33%)         
  Forced fumbles from big hits                0.0                     0.0                     0.0                     0.0                     
  Big hits (ball knocked loose)               0.0                     1.0                     0.0                     1.0                     
  Opponent passing while on field             169 att, 1156 yds       173 att, 1203 yds       167 att, 1390 yds       179 att, 1167 yds       
  Opponent rushing while on field             100-396 (4.0 ypc)       101-341 (3.4 ypc)       104-496 (4.8 ypc)       104-412 (4.0 ypc)       
  QB hesitation from your play                net +15.1  (peak +6.9,  net +10.8  (peak +5.5,  net -7.1  (peak +4.8, l net +11.5  (peak +5.1,  
  Defense momentum from your play             net +16.6  (peak +9.0,  net +11.7  (peak +6.4,  net -5.1  (peak +5.3, l net +14.2  (peak +6.2,  
  Average stamina                             82%                     81%                     77%                     79%                     
  Lowest stamina                              45%                     37%                     46%                     36%                     
```

### 40 games per block (comparison)
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              coach                   conservative            aggressive              balanced                
  game rating                                 70.5 +-1.2              68.9 +-1.0              67.5 +-1.0              68.3 +-1.2              
  coverage grade (per game mean)              70.9 +-1.3              65.9 +-1.5              66.7 +-1.4              69.1 +-1.3              
  help grade (per game mean)                  70.7 +-1.4              67.4 +-1.4              67.3 +-1.3              65.1 +-1.3              
  run grade (per game mean)                   69.8 +-2.1              72.0 +-2.5              69.4 +-2.0              67.9 +-2.4              
  rating vs coach (paired)                    -                       -1.5 +-1.2              -2.9 +-1.3              -2.2 +-1.2              
  team points against (total)                 750                     762                     752                     796                     
  Snaps played                                2433                    2493                    2273                    2462                    
  Deep-help reps won                          242/407  (59%)          222/413  (54%)          202/375  (54%)          202/407  (50%)          
  Coverage snaps / targets                    1145 / 190              1085 / 201              1067 / 188              1140 / 191              
  Completions / yards allowed                 122 / 1292              141 / 1498              118 / 1361              124 / 1297              
  Passes defended / interceptions             21 / 6                  24 / 4                  15 / 6                  25 / 2                  
  Incomplete: QB missed / dropped             29 / 14                 27 / 6                  39 / 4                  37 / 5                  
  Explosive plays allowed in coverage         13.0                    9.0                     17.0                    12.0                    
  Explosive plays by the offense while on field125.0                   140.0                   125.0                   133.0                   
  Run-support reps won                        227/428  (53%)          254/462  (55%)          191/385  (50%)          207/437  (47%)          
  QB pressures / sacks                        7 / 2.5                 3 / 0.0                 4 / 1.0                 3 / 1.0                 
  Pressure rate (blitz reps won)              7/30  (23%)             3/29  (10%)             4/22  (18%)             3/22  (14%)             
  Tackles                                     225  (170 solo, 55 assi 253  (178 solo, 75 assi 211  (143 solo, 68 assi 224  (155 solo, 69 assi 
  Tackles for loss                            15.5                    14.0                    15.5                    10.5                    
  Forced fumbles / recoveries                 1 / 0                   1 / 0                   1 / 0                   0 / 1                   
  Missed tackles                              125 of 350  (36%)       144 of 397  (36%)       100 of 311  (32%)       136 of 360  (38%)       
  Forced fumbles from big hits                0.0                     0.0                     0.0                     0.0                     
  Big hits (ball knocked loose)               1.0                     5.0                     1.0                     3.0                     
  Opponent passing while on field             1367 att, 9664 yds      1340 att, 9777 yds      1275 att, 8936 yds      1365 att, 9627 yds      
  Opponent rushing while on field             932-3461 (3.7 ypc)      1009-3932 (3.9 ypc)     867-3426 (4.0 ypc)      960-3646 (3.8 ypc)      
  QB hesitation from your play                net +113.9  (peak +46.3 net +31.5  (peak +40.3, net +34.7  (peak +39.9, net -1.8  (peak +38.8,  
  Defense momentum from your play             net +129.9  (peak +51.6 net +47.3  (peak +47.2, net +54.8  (peak +45.4, net +12.1  (peak +43.0, 
  Average stamina                             79%                     81%                     79%                     80%                     
  Lowest stamina                              35%                     38%                     35%                     35%                     
```

(FS S_F: see docs/stance_blocks_FS.md)

## CORRECTION (DL follow-up, 2026-11-27)

The 40-game DT result above (coach 5.6 points WORSE than balanced) did not reproduce: with 100 games per block and 8 stances (docs/dl_stances.md) coach is +4.3 for the DT and +2.9 for the DE. Per-block means for the same stance moved by about 5 points between two seed sets, so DT results need 300+ games per block to resolve differences under 3 points. Conservative and balanced are identical stances for the whole DL (the stance table maps conservative to the defaults).
