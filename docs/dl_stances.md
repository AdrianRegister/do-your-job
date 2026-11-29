# DL stance decomposition (75 overall, KC, 100 games per block, seed 3)

Custom stances use name~group:option (tools/stance_blocks.gd). Each block: same opponents/seeds.

## DT_L
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              balanced                coach                   jump~dl_jump:jump       delay~dl_jump:delay     speed~dl_rush:speed     spin~dl_rush:spin       bull~dl_rush:bull       jumpspin~dl_jump:jump~dl_rush:spin~dl_run:pene
  game rating                                 59.4 +-1.1              63.7 +-1.4              59.1 +-1.4              58.8 +-0.9              63.0 +-1.3              64.7 +-1.2              56.0 +-1.0              64.2 +-1.4              
  run grade (per game mean)                   62.1 +-1.2              66.4 +-1.0              64.5 +-1.2              64.3 +-1.2              60.8 +-1.3              61.9 +-1.1              60.4 +-1.1              65.8 +-1.1              
  rush grade (per game mean)                  58.1 +-1.4              68.0 +-1.8              63.2 +-1.5              56.1 +-1.1              63.9 +-1.6              66.0 +-1.6              54.2 +-1.2              69.9 +-1.6              
  rating vs balanced (paired)                 -                       +4.3 +-1.4              -0.3 +-1.2              -0.6 +-0.9              +3.6 +-0.9              +5.4 +-1.1              -3.4 +-1.0              +4.8 +-1.3              
  team points against (total)                 2143                    2194                    2127                    1987                    2233                    2161                    2157                    2189                    
  Snaps played                                4836                    4583                    4725                    4922                    4742                    4339                    4574                    4091                    
  Pressure rate                               7.4% of rushes  (NFL: a 11.5% of rushes  (NFL:  9.5% of rushes  (NFL: a 6.4% of rushes  (NFL: a 9.8% of rushes  (NFL: a 10.8% of rushes  (NFL:  5.5% of rushes  (NFL: a 12.5% of rushes  (NFL:  
  Pressures / sacks                           198 / 29.5              280 / 53.5              246 / 35.5              174 / 35.0              256 / 48.0              254 / 53.0              137 / 22.0              268 / 38.0              
  Dominant rushes (you beat him cleanly)      78.0                    105.0                   93.0                    70.0                    97.0                    99.0                    51.0                    102.0                   
  Run-stop wins                               543/1589  (34%)         597/1512  (39%)         546/1463  (37%)         596/1619  (37%)         506/1566  (32%)         490/1466  (33%)         484/1526  (32%)         523/1351  (39%)         
  Tackles                                     213  (135 solo, 78 assi 223  (136 solo, 87 assi 218  (134 solo, 84 assi 245  (156 solo, 89 assi 224  (142 solo, 82 assi 235  (155 solo, 80 assi 177  (105 solo, 72 assi 209  (146 solo, 63 assi 
  Tackles for loss                            65.5                    103.0                   79.0                    86.0                    84.5                    87.5                    54.0                    85.5                    
  Forced fumbles / recoveries                 6 / 5                   5 / 5                   5 / 4                   5 / 6                   5 / 2                   10 / 7                  7 / 4                   8 / 5                   
  Run stuffs (0 or fewer yards)               154.0                   221.0                   171.0                   189.0                   151.0                   131.0                   125.0                   184.0                   
  Free chases that got there                  155/551  (28%)          142/522  (27%)          153/533  (29%)          155/568  (27%)          146/552  (26%)          136/496  (27%)          147/518  (28%)          148/477  (31%)          
  Offside penalties                           0.0                     90.0                    112.0                   0.0                     0.0                     0.0                     0.0                     105.0                   
  Opponent rushing while on field             1845-8028 (4.4 ypc)     1742-7423 (4.3 ypc)     1722-7055 (4.1 ypc)     1849-7889 (4.3 ypc)     1830-7778 (4.3 ypc)     1667-7137 (4.3 ypc)     1761-7521 (4.3 ypc)     1557-6474 (4.2 ypc)     
  Sacks by the defense while on field         141.0                   151.0                   130.0                   161.0                   158.0                   146.0                   115.0                   115.0                   
  Get-off reads: best chosen (read right)     0 of 4267  (2980)       2826 of 4039  (2826)    2679 of 4170  (2952)    1612 of 4336  (2985)    0 of 4170  (2872)       0 of 3825  (2639)       0 of 4039  (2805)       2199 of 3594  (2499)    
  QB rattled by your pressure                 net -135.2  (peak +33.3 net -67.8  (peak +49.1, net -105.5  (peak +41.2 net -147.5  (peak +34.1 net -96.1  (peak +44.2, net -79.5  (peak +43.7, net -155.6  (peak +26.8 net -63.8  (peak +42.7, 
  Defense momentum from your play             net -616.6  (peak +66.9 net -523.5  (peak +86.0 net -615.1  (peak +73.3 net -597.9  (peak +69.0 net -557.7  (peak +78.1 net -473.8  (peak +81.2 net -646.8  (peak +60.3 net -514.9  (peak +78.5 
  Average stamina                             87%                     86%                     86%                     87%                     86%                     86%                     86%                     86%                     
  Lowest stamina                              39%                     24%                     33%                     53%                     46%                     12%                     16%                     28%                     
done
```

## DE_L
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              balanced                coach                   jump~dl_jump:jump       delay~dl_jump:delay     speed~dl_rush:speed     spin~dl_rush:spin       bull~dl_rush:bull       jumpspin~dl_jump:jump~dl_rush:spin~dl_run:pene
  game rating                                 55.6 +-1.0              58.5 +-1.1              53.3 +-1.0              55.2 +-0.9              56.6 +-1.0              56.7 +-1.0              53.4 +-0.8              58.4 +-1.3              
  run grade (per game mean)                   58.2 +-1.1              64.8 +-1.1              62.1 +-1.0              61.8 +-1.2              59.3 +-1.1              59.2 +-1.1              59.5 +-1.0              63.2 +-1.1              
  rush grade (per game mean)                  54.2 +-1.3              59.5 +-1.4              57.8 +-1.3              51.5 +-1.1              55.4 +-1.2              55.1 +-1.2              50.0 +-1.1              63.3 +-1.5              
  rating vs balanced (paired)                 -                       +2.9 +-1.5              -2.2 +-1.3              -0.4 +-1.0              +1.0 +-0.9              +1.1 +-1.1              -2.2 +-1.0              +2.8 +-1.5              
  team points against (total)                 2126                    1988                    2028                    2063                    2031                    2141                    2117                    2033                    
  Snaps played                                4817                    4557                    4654                    4895                    4750                    4335                    4586                    4041                    
  Pressure rate                               5.5% of rushes  (NFL: a 7.8% of rushes  (NFL: a 7.0% of rushes  (NFL: a 4.5% of rushes  (NFL: a 6.0% of rushes  (NFL: a 5.8% of rushes  (NFL: a 3.8% of rushes  (NFL: a 9.3% of rushes  (NFL: a 
  Pressures / sacks                           149 / 38.0              201 / 50.5              179 / 40.5              126 / 29.5              164 / 28.0              146 / 36.0              99 / 22.5               206 / 44.0              
  Dominant rushes (you beat him cleanly)      58.0                    73.0                    70.0                    44.0                    57.0                    52.0                    45.0                    87.0                    
  Run-stop wins                               561/1885  (30%)         632/1694  (37%)         600/1765  (34%)         649/1906  (34%)         564/1827  (31%)         500/1631  (31%)         565/1805  (31%)         543/1532  (35%)         
  Tackles                                     187  (118 solo, 69 assi 211  (137 solo, 74 assi 180  (118 solo, 62 assi 193  (127 solo, 66 assi 185  (116 solo, 69 assi 165  (105 solo, 60 assi 163  (99 solo, 64 assis 185  (128 solo, 57 assi 
  Tackles for loss                            74.5                    111.0                   76.0                    75.5                    67.5                    74.0                    58.5                    95.5                    
  Forced fumbles / recoveries                 8 / 4                   7 / 6                   6 / 3                   8 / 4                   4 / 2                   3 / 5                   4 / 4                   5 / 2                   
  Run stuffs (0 or fewer yards)               161.0                   210.0                   185.0                   192.0                   162.0                   151.0                   178.0                   182.0                   
  Free chases that got there                  16/51  (31%)            18/59  (31%)            14/40  (35%)            10/29  (34%)            17/51  (33%)            22/56  (39%)            18/43  (42%)            17/41  (41%)            
  Offside penalties                           0.0                     76.0                    151.0                   0.0                     0.0                     0.0                     0.0                     124.0                   
  Opponent rushing while on field             1821-7505 (4.1 ypc)     1647-7131 (4.3 ypc)     1696-6565 (3.9 ypc)     1848-7617 (4.1 ypc)     1785-7596 (4.3 ypc)     1588-6638 (4.2 ypc)     1756-7506 (4.3 ypc)     1475-6342 (4.3 ypc)     
  Sacks by the defense while on field         181.0                   171.0                   194.0                   166.0                   171.0                   158.0                   135.0                   170.0                   
  Get-off reads: best chosen (read right)     0 of 4608  (3147)       2994 of 4340  (2994)    2636 of 4457  (3065)    1803 of 4712  (3188)    0 of 4556  (3084)       0 of 4135  (2869)       0 of 4402  (2971)       2285 of 3870  (2645)    
  QB rattled by your pressure                 net -153.3  (peak +32.8 net -116.2  (peak +42.3 net -124.2  (peak +37.1 net -177.1  (peak +28.7 net -156.5  (peak +33.8 net -142.1  (peak +34.0 net -174.9  (peak +22.7 net -86.1  (peak +43.4, 
  Defense momentum from your play             net -715.6  (peak +65.2 net -610.1  (peak +87.6 net -738.1  (peak +69.5 net -710.3  (peak +70.8 net -714.5  (peak +69.6 net -644.2  (peak +69.7 net -712.4  (peak +62.0 net -613.2  (peak +81.2 
  Average stamina                             86%                     86%                     86%                     87%                     86%                     86%                     86%                     85%                     
  Lowest stamina                              30%                     23%                     26%                     44%                     33%                     27%                     27%                     15%                     
done
```
