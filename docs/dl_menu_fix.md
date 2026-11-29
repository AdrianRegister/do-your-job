# DL menu fix (2026-11-27)

Changes: (1) conservative stance = swim / squeeze / delay (was identical to balanced); (2) opponent type is now relative to his own position (data/choices.json styles.baseline, ChoiceBook.style_of), so DL rush, LB blitz, LB engage, OL/TE/RB/CB/S style bonuses vary; (3) DL game rating loses 3 per offside flag (was 4).

100 games per block, 75-overall DT and DE, same seeds (tools/stance_blocks.gd); full output:

## DT_L
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              balanced                coach                   conservative            aggressive              jump~dl_jump:jump       bull~dl_rush:bull       swim~dl_rush:swim       spin~dl_rush:spin       
  game rating                                 59.4 +-1.1              63.4 +-1.2              59.2 +-1.1              64.9 +-1.3              60.2 +-1.3              59.3 +-1.2              60.6 +-1.2              62.9 +-1.2              
  run grade (per game mean)                   62.1 +-1.2              66.6 +-1.0              64.8 +-1.3              66.1 +-1.2              64.5 +-1.2              59.6 +-1.1              60.2 +-1.2              61.5 +-1.1              
  rush grade (per game mean)                  58.1 +-1.4              65.7 +-1.6              56.5 +-1.3              68.7 +-1.6              63.2 +-1.5              59.3 +-1.5              60.9 +-1.5              63.6 +-1.5              
  rating vs balanced (paired)                 -                       +4.0 +-1.3              -0.2 +-1.0              +5.5 +-1.2              +0.8 +-1.2              -0.1 +-1.1              +1.2 +-1.0              +3.5 +-1.2              
  team points against (total)                 2143                    2132                    2175                    2244                    2127                    2190                    2198                    2142                    
  Snaps played                                4836                    4279                    4868                    4099                    4725                    4588                    4763                    4352                    
  Pressure rate                               7.4% of rushes  (NFL: a 10.3% of rushes  (NFL:  6.7% of rushes  (NFL: a 12.1% of rushes  (NFL:  9.5% of rushes  (NFL: a 7.7% of rushes  (NFL: a 8.4% of rushes  (NFL: a 9.6% of rushes  (NFL: a 
  Pressures / sacks                           198 / 29.5              241 / 47.5              180 / 22.5              259 / 34.5              246 / 35.5              196 / 40.5              221 / 45.0              228 / 48.5              
  Dominant rushes (you beat him cleanly)      78.0                    82.0                    66.0                    92.0                    93.0                    76.0                    87.0                    87.0                    
  Run-stop wins                               543/1589  (34%)         540/1356  (40%)         598/1606  (37%)         530/1357  (39%)         546/1463  (37%)         456/1500  (30%)         498/1575  (32%)         491/1485  (33%)         
  Tackles                                     213  (135 solo, 78 assi 211  (138 solo, 73 assi 220  (141 solo, 79 assi 200  (139 solo, 61 assi 218  (134 solo, 84 assi 202  (132 solo, 70 assi 213  (131 solo, 82 assi 234  (151 solo, 83 assi 
  Tackles for loss                            65.5                    94.5                    77.5                    79.0                    79.0                    72.0                    73.5                    84.0                    
  Forced fumbles / recoveries                 6 / 5                   7 / 4                   3 / 2                   6 / 2                   5 / 4                   9 / 6                   4 / 3                   10 / 4                  
  Run stuffs (0 or fewer yards)               154.0                   179.0                   195.0                   176.0                   171.0                   114.0                   147.0                   130.0                   
  Free chases that got there                  155/551  (28%)          127/475  (27%)          161/568  (28%)          147/488  (30%)          153/533  (29%)          156/518  (30%)          155/552  (28%)          133/479  (28%)          
  Offside penalties                           0.0                     87.0                    0.0                     97.0                    112.0                   0.0                     0.0                     0.0                     
  Opponent rushing while on field             1845-8028 (4.4 ypc)     1574-6941 (4.4 ypc)     1843-7708 (4.2 ypc)     1575-6636 (4.2 ypc)     1722-7055 (4.1 ypc)     1721-7428 (4.3 ypc)     1838-7512 (4.1 ypc)     1672-7228 (4.3 ypc)     
  Sacks by the defense while on field         141.0                   151.0                   158.0                   112.0                   130.0                   137.0                   155.0                   151.0                   
  Get-off reads: best chosen (read right)     0 of 4267  (2980)       2629 of 3791  (2629)    1596 of 4279  (2948)    2191 of 3589  (2506)    2679 of 4170  (2952)    0 of 4052  (2809)       0 of 4192  (2908)       0 of 3849  (2649)       
  QB rattled by your pressure                 net -135.2  (peak +33.3 net -83.9  (peak +44.8, net -147.7  (peak +29.8 net -66.0  (peak +42.1, net -105.5  (peak +41.2 net -126.4  (peak +35.6 net -111.6  (peak +42.0 net -89.9  (peak +41.3, 
  Defense momentum from your play             net -616.6  (peak +66.9 net -518.0  (peak +82.4 net -588.6  (peak +69.5 net -502.8  (peak +77.2 net -615.1  (peak +73.3 net -617.8  (peak +67.0 net -591.6  (peak +74.6 net -499.3  (peak +75.8 
  Average stamina                             87%                     86%                     86%                     86%                     86%                     86%                     86%                     86%                     
  Lowest stamina                              39%                     40%                     28%                     28%                     33%                     16%                     43%                     7%                      
done
```

## DE_L
```
COMPARISON (game rating mean +- standard error, then the main stat lines side by side)
                                              balanced                coach                   conservative            aggressive              jump~dl_jump:jump       bull~dl_rush:bull       swim~dl_rush:swim       spin~dl_rush:spin       
  game rating                                 55.6 +-1.0              60.5 +-1.1              56.5 +-0.9              58.7 +-1.0              54.8 +-1.0              54.9 +-0.9              56.6 +-1.0              55.8 +-0.9              
  run grade (per game mean)                   58.2 +-1.1              66.4 +-1.2              63.7 +-1.2              63.1 +-1.0              62.1 +-1.0              59.8 +-1.1              58.4 +-1.0              59.0 +-1.1              
  rush grade (per game mean)                  54.2 +-1.3              60.1 +-1.3              52.7 +-1.2              61.9 +-1.4              57.8 +-1.3              52.1 +-1.2              55.6 +-1.2              54.0 +-1.0              
  rating vs balanced (paired)                 -                       +4.9 +-1.3              +0.9 +-0.9              +3.1 +-1.3              -0.7 +-1.2              -0.7 +-1.0              +1.0 +-1.1              +0.3 +-1.1              
  team points against (total)                 2126                    1877                    1971                    2068                    2028                    2129                    2090                    2151                    
  Snaps played                                4817                    4304                    4780                    4035                    4654                    4585                    4722                    4347                    
  Pressure rate                               5.5% of rushes  (NFL: a 8.0% of rushes  (NFL: a 4.9% of rushes  (NFL: a 8.7% of rushes  (NFL: a 7.0% of rushes  (NFL: a 4.7% of rushes  (NFL: a 6.1% of rushes  (NFL: a 5.3% of rushes  (NFL: a 
  Pressures / sacks                           149 / 38.0              195 / 51.5              136 / 33.5              191 / 38.5              179 / 40.5              122 / 29.5              167 / 42.5              134 / 34.5              
  Dominant rushes (you beat him cleanly)      58.0                    68.0                    43.0                    79.0                    70.0                    49.0                    63.0                    53.0                    
  Run-stop wins                               561/1885  (30%)         628/1598  (39%)         657/1824  (36%)         537/1526  (35%)         600/1765  (34%)         573/1817  (32%)         531/1797  (30%)         495/1627  (30%)         
  Tackles                                     187  (118 solo, 69 assi 206  (141 solo, 65 assi 195  (126 solo, 69 assi 179  (126 solo, 53 assi 180  (118 solo, 62 assi 171  (112 solo, 59 assi 196  (124 solo, 72 assi 165  (104 solo, 61 assi 
  Tackles for loss                            74.5                    102.0                   79.5                    94.0                    76.0                    66.0                    81.5                    71.0                    
  Forced fumbles / recoveries                 8 / 4                   10 / 5                  7 / 2                   5 / 2                   6 / 3                   5 / 5                   4 / 2                   3 / 5                   
  Run stuffs (0 or fewer yards)               161.0                   203.0                   189.0                   189.0                   185.0                   177.0                   164.0                   151.0                   
  Free chases that got there                  16/51  (31%)            20/44  (45%)            17/58  (29%)            16/44  (36%)            14/40  (35%)            18/43  (42%)            20/55  (36%)            23/55  (42%)            
  Offside penalties                           0.0                     68.0                    0.0                     122.0                   151.0                   0.0                     0.0                     0.0                     
  Opponent rushing while on field             1821-7505 (4.1 ypc)     1561-6707 (4.3 ypc)     1793-7274 (4.1 ypc)     1474-6318 (4.3 ypc)     1696-6565 (3.9 ypc)     1769-7502 (4.2 ypc)     1755-7132 (4.1 ypc)     1586-6682 (4.2 ypc)     
  Sacks by the defense while on field         181.0                   176.0                   181.0                   155.0                   194.0                   138.0                   176.0                   160.0                   
  Get-off reads: best chosen (read right)     0 of 4608  (3147)       2797 of 4116  (2797)    1744 of 4580  (3119)    2275 of 3856  (2623)    2636 of 4457  (3065)    0 of 4408  (2989)       0 of 4513  (3093)       0 of 4143  (2863)       
  QB rattled by your pressure                 net -153.3  (peak +32.8 net -110.3  (peak +41.0 net -166.0  (peak +29.0 net -94.7  (peak +40.4, net -124.2  (peak +37.1 net -162.7  (peak +26.9 net -143.4  (peak +38.0 net -148.3  (peak +32.8 
  Defense momentum from your play             net -715.6  (peak +65.2 net -567.3  (peak +82.3 net -659.7  (peak +67.6 net -616.9  (peak +80.7 net -738.1  (peak +69.5 net -691.8  (peak +65.0 net -680.0  (peak +76.2 net -659.3  (peak +68.2 
  Average stamina                             86%                     86%                     86%                     85%                     86%                     85%                     86%                     86%                     
  Lowest stamina                              30%                     27%                     36%                     0%                      26%                     27%                     48%                     27%                     
done
```
