(* A fun over pairs of one of 1000 constructors and an int, and a case over
   records whose first field is one of them, checked within
   --match-work=40000 (.cargs): with a tuple's or a record's first column
   spread into its fields before the rules are indexed by the head of their
   first column, each takes 14001 steps, where specialising every rule
   before each by the tuple took 1015002. *)
datatype t = C0 | C1 | C2 | C3 | C4 | C5 | C6 | C7 | C8 | C9 | C10 | C11 | C12 | C13 | C14 | C15
  | C16 | C17 | C18 | C19 | C20 | C21 | C22 | C23 | C24 | C25 | C26 | C27 | C28 | C29 | C30 | C31
  | C32 | C33 | C34 | C35 | C36 | C37 | C38 | C39 | C40 | C41 | C42 | C43 | C44 | C45 | C46 | C47
  | C48 | C49 | C50 | C51 | C52 | C53 | C54 | C55 | C56 | C57 | C58 | C59 | C60 | C61 | C62 | C63
  | C64 | C65 | C66 | C67 | C68 | C69 | C70 | C71 | C72 | C73 | C74 | C75 | C76 | C77 | C78 | C79
  | C80 | C81 | C82 | C83 | C84 | C85 | C86 | C87 | C88 | C89 | C90 | C91 | C92 | C93 | C94 | C95
  | C96 | C97 | C98 | C99 | C100 | C101 | C102 | C103 | C104 | C105 | C106 | C107 | C108 | C109
  | C110 | C111 | C112 | C113 | C114 | C115 | C116 | C117 | C118 | C119 | C120 | C121 | C122 | C123
  | C124 | C125 | C126 | C127 | C128 | C129 | C130 | C131 | C132 | C133 | C134 | C135 | C136 | C137
  | C138 | C139 | C140 | C141 | C142 | C143 | C144 | C145 | C146 | C147 | C148 | C149 | C150 | C151
  | C152 | C153 | C154 | C155 | C156 | C157 | C158 | C159 | C160 | C161 | C162 | C163 | C164 | C165
  | C166 | C167 | C168 | C169 | C170 | C171 | C172 | C173 | C174 | C175 | C176 | C177 | C178 | C179
  | C180 | C181 | C182 | C183 | C184 | C185 | C186 | C187 | C188 | C189 | C190 | C191 | C192 | C193
  | C194 | C195 | C196 | C197 | C198 | C199 | C200 | C201 | C202 | C203 | C204 | C205 | C206 | C207
  | C208 | C209 | C210 | C211 | C212 | C213 | C214 | C215 | C216 | C217 | C218 | C219 | C220 | C221
  | C222 | C223 | C224 | C225 | C226 | C227 | C228 | C229 | C230 | C231 | C232 | C233 | C234 | C235
  | C236 | C237 | C238 | C239 | C240 | C241 | C242 | C243 | C244 | C245 | C246 | C247 | C248 | C249
  | C250 | C251 | C252 | C253 | C254 | C255 | C256 | C257 | C258 | C259 | C260 | C261 | C262 | C263
  | C264 | C265 | C266 | C267 | C268 | C269 | C270 | C271 | C272 | C273 | C274 | C275 | C276 | C277
  | C278 | C279 | C280 | C281 | C282 | C283 | C284 | C285 | C286 | C287 | C288 | C289 | C290 | C291
  | C292 | C293 | C294 | C295 | C296 | C297 | C298 | C299 | C300 | C301 | C302 | C303 | C304 | C305
  | C306 | C307 | C308 | C309 | C310 | C311 | C312 | C313 | C314 | C315 | C316 | C317 | C318 | C319
  | C320 | C321 | C322 | C323 | C324 | C325 | C326 | C327 | C328 | C329 | C330 | C331 | C332 | C333
  | C334 | C335 | C336 | C337 | C338 | C339 | C340 | C341 | C342 | C343 | C344 | C345 | C346 | C347
  | C348 | C349 | C350 | C351 | C352 | C353 | C354 | C355 | C356 | C357 | C358 | C359 | C360 | C361
  | C362 | C363 | C364 | C365 | C366 | C367 | C368 | C369 | C370 | C371 | C372 | C373 | C374 | C375
  | C376 | C377 | C378 | C379 | C380 | C381 | C382 | C383 | C384 | C385 | C386 | C387 | C388 | C389
  | C390 | C391 | C392 | C393 | C394 | C395 | C396 | C397 | C398 | C399 | C400 | C401 | C402 | C403
  | C404 | C405 | C406 | C407 | C408 | C409 | C410 | C411 | C412 | C413 | C414 | C415 | C416 | C417
  | C418 | C419 | C420 | C421 | C422 | C423 | C424 | C425 | C426 | C427 | C428 | C429 | C430 | C431
  | C432 | C433 | C434 | C435 | C436 | C437 | C438 | C439 | C440 | C441 | C442 | C443 | C444 | C445
  | C446 | C447 | C448 | C449 | C450 | C451 | C452 | C453 | C454 | C455 | C456 | C457 | C458 | C459
  | C460 | C461 | C462 | C463 | C464 | C465 | C466 | C467 | C468 | C469 | C470 | C471 | C472 | C473
  | C474 | C475 | C476 | C477 | C478 | C479 | C480 | C481 | C482 | C483 | C484 | C485 | C486 | C487
  | C488 | C489 | C490 | C491 | C492 | C493 | C494 | C495 | C496 | C497 | C498 | C499 | C500 | C501
  | C502 | C503 | C504 | C505 | C506 | C507 | C508 | C509 | C510 | C511 | C512 | C513 | C514 | C515
  | C516 | C517 | C518 | C519 | C520 | C521 | C522 | C523 | C524 | C525 | C526 | C527 | C528 | C529
  | C530 | C531 | C532 | C533 | C534 | C535 | C536 | C537 | C538 | C539 | C540 | C541 | C542 | C543
  | C544 | C545 | C546 | C547 | C548 | C549 | C550 | C551 | C552 | C553 | C554 | C555 | C556 | C557
  | C558 | C559 | C560 | C561 | C562 | C563 | C564 | C565 | C566 | C567 | C568 | C569 | C570 | C571
  | C572 | C573 | C574 | C575 | C576 | C577 | C578 | C579 | C580 | C581 | C582 | C583 | C584 | C585
  | C586 | C587 | C588 | C589 | C590 | C591 | C592 | C593 | C594 | C595 | C596 | C597 | C598 | C599
  | C600 | C601 | C602 | C603 | C604 | C605 | C606 | C607 | C608 | C609 | C610 | C611 | C612 | C613
  | C614 | C615 | C616 | C617 | C618 | C619 | C620 | C621 | C622 | C623 | C624 | C625 | C626 | C627
  | C628 | C629 | C630 | C631 | C632 | C633 | C634 | C635 | C636 | C637 | C638 | C639 | C640 | C641
  | C642 | C643 | C644 | C645 | C646 | C647 | C648 | C649 | C650 | C651 | C652 | C653 | C654 | C655
  | C656 | C657 | C658 | C659 | C660 | C661 | C662 | C663 | C664 | C665 | C666 | C667 | C668 | C669
  | C670 | C671 | C672 | C673 | C674 | C675 | C676 | C677 | C678 | C679 | C680 | C681 | C682 | C683
  | C684 | C685 | C686 | C687 | C688 | C689 | C690 | C691 | C692 | C693 | C694 | C695 | C696 | C697
  | C698 | C699 | C700 | C701 | C702 | C703 | C704 | C705 | C706 | C707 | C708 | C709 | C710 | C711
  | C712 | C713 | C714 | C715 | C716 | C717 | C718 | C719 | C720 | C721 | C722 | C723 | C724 | C725
  | C726 | C727 | C728 | C729 | C730 | C731 | C732 | C733 | C734 | C735 | C736 | C737 | C738 | C739
  | C740 | C741 | C742 | C743 | C744 | C745 | C746 | C747 | C748 | C749 | C750 | C751 | C752 | C753
  | C754 | C755 | C756 | C757 | C758 | C759 | C760 | C761 | C762 | C763 | C764 | C765 | C766 | C767
  | C768 | C769 | C770 | C771 | C772 | C773 | C774 | C775 | C776 | C777 | C778 | C779 | C780 | C781
  | C782 | C783 | C784 | C785 | C786 | C787 | C788 | C789 | C790 | C791 | C792 | C793 | C794 | C795
  | C796 | C797 | C798 | C799 | C800 | C801 | C802 | C803 | C804 | C805 | C806 | C807 | C808 | C809
  | C810 | C811 | C812 | C813 | C814 | C815 | C816 | C817 | C818 | C819 | C820 | C821 | C822 | C823
  | C824 | C825 | C826 | C827 | C828 | C829 | C830 | C831 | C832 | C833 | C834 | C835 | C836 | C837
  | C838 | C839 | C840 | C841 | C842 | C843 | C844 | C845 | C846 | C847 | C848 | C849 | C850 | C851
  | C852 | C853 | C854 | C855 | C856 | C857 | C858 | C859 | C860 | C861 | C862 | C863 | C864 | C865
  | C866 | C867 | C868 | C869 | C870 | C871 | C872 | C873 | C874 | C875 | C876 | C877 | C878 | C879
  | C880 | C881 | C882 | C883 | C884 | C885 | C886 | C887 | C888 | C889 | C890 | C891 | C892 | C893
  | C894 | C895 | C896 | C897 | C898 | C899 | C900 | C901 | C902 | C903 | C904 | C905 | C906 | C907
  | C908 | C909 | C910 | C911 | C912 | C913 | C914 | C915 | C916 | C917 | C918 | C919 | C920 | C921
  | C922 | C923 | C924 | C925 | C926 | C927 | C928 | C929 | C930 | C931 | C932 | C933 | C934 | C935
  | C936 | C937 | C938 | C939 | C940 | C941 | C942 | C943 | C944 | C945 | C946 | C947 | C948 | C949
  | C950 | C951 | C952 | C953 | C954 | C955 | C956 | C957 | C958 | C959 | C960 | C961 | C962 | C963
  | C964 | C965 | C966 | C967 | C968 | C969 | C970 | C971 | C972 | C973 | C974 | C975 | C976 | C977
  | C978 | C979 | C980 | C981 | C982 | C983 | C984 | C985 | C986 | C987 | C988 | C989 | C990 | C991
  | C992 | C993 | C994 | C995 | C996 | C997 | C998 | C999
fun pick (C0, x) = x
  | pick (C1, x) = x + 1
  | pick (C2, x) = x + 2
  | pick (C3, x) = x + 3
  | pick (C4, x) = x + 4
  | pick (C5, x) = x + 5
  | pick (C6, x) = x + 6
  | pick (C7, x) = x + 7
  | pick (C8, x) = x + 8
  | pick (C9, x) = x + 9
  | pick (C10, x) = x + 10
  | pick (C11, x) = x + 11
  | pick (C12, x) = x + 12
  | pick (C13, x) = x + 13
  | pick (C14, x) = x + 14
  | pick (C15, x) = x + 15
  | pick (C16, x) = x + 16
  | pick (C17, x) = x + 17
  | pick (C18, x) = x + 18
  | pick (C19, x) = x + 19
  | pick (C20, x) = x + 20
  | pick (C21, x) = x + 21
  | pick (C22, x) = x + 22
  | pick (C23, x) = x + 23
  | pick (C24, x) = x + 24
  | pick (C25, x) = x + 25
  | pick (C26, x) = x + 26
  | pick (C27, x) = x + 27
  | pick (C28, x) = x + 28
  | pick (C29, x) = x + 29
  | pick (C30, x) = x + 30
  | pick (C31, x) = x + 31
  | pick (C32, x) = x + 32
  | pick (C33, x) = x + 33
  | pick (C34, x) = x + 34
  | pick (C35, x) = x + 35
  | pick (C36, x) = x + 36
  | pick (C37, x) = x + 37
  | pick (C38, x) = x + 38
  | pick (C39, x) = x + 39
  | pick (C40, x) = x + 40
  | pick (C41, x) = x + 41
  | pick (C42, x) = x + 42
  | pick (C43, x) = x + 43
  | pick (C44, x) = x + 44
  | pick (C45, x) = x + 45
  | pick (C46, x) = x + 46
  | pick (C47, x) = x + 47
  | pick (C48, x) = x + 48
  | pick (C49, x) = x + 49
  | pick (C50, x) = x + 50
  | pick (C51, x) = x + 51
  | pick (C52, x) = x + 52
  | pick (C53, x) = x + 53
  | pick (C54, x) = x + 54
  | pick (C55, x) = x + 55
  | pick (C56, x) = x + 56
  | pick (C57, x) = x + 57
  | pick (C58, x) = x + 58
  | pick (C59, x) = x + 59
  | pick (C60, x) = x + 60
  | pick (C61, x) = x + 61
  | pick (C62, x) = x + 62
  | pick (C63, x) = x + 63
  | pick (C64, x) = x + 64
  | pick (C65, x) = x + 65
  | pick (C66, x) = x + 66
  | pick (C67, x) = x + 67
  | pick (C68, x) = x + 68
  | pick (C69, x) = x + 69
  | pick (C70, x) = x + 70
  | pick (C71, x) = x + 71
  | pick (C72, x) = x + 72
  | pick (C73, x) = x + 73
  | pick (C74, x) = x + 74
  | pick (C75, x) = x + 75
  | pick (C76, x) = x + 76
  | pick (C77, x) = x + 77
  | pick (C78, x) = x + 78
  | pick (C79, x) = x + 79
  | pick (C80, x) = x + 80
  | pick (C81, x) = x + 81
  | pick (C82, x) = x + 82
  | pick (C83, x) = x + 83
  | pick (C84, x) = x + 84
  | pick (C85, x) = x + 85
  | pick (C86, x) = x + 86
  | pick (C87, x) = x + 87
  | pick (C88, x) = x + 88
  | pick (C89, x) = x + 89
  | pick (C90, x) = x + 90
  | pick (C91, x) = x + 91
  | pick (C92, x) = x + 92
  | pick (C93, x) = x + 93
  | pick (C94, x) = x + 94
  | pick (C95, x) = x + 95
  | pick (C96, x) = x + 96
  | pick (C97, x) = x + 97
  | pick (C98, x) = x + 98
  | pick (C99, x) = x + 99
  | pick (C100, x) = x + 100
  | pick (C101, x) = x + 101
  | pick (C102, x) = x + 102
  | pick (C103, x) = x + 103
  | pick (C104, x) = x + 104
  | pick (C105, x) = x + 105
  | pick (C106, x) = x + 106
  | pick (C107, x) = x + 107
  | pick (C108, x) = x + 108
  | pick (C109, x) = x + 109
  | pick (C110, x) = x + 110
  | pick (C111, x) = x + 111
  | pick (C112, x) = x + 112
  | pick (C113, x) = x + 113
  | pick (C114, x) = x + 114
  | pick (C115, x) = x + 115
  | pick (C116, x) = x + 116
  | pick (C117, x) = x + 117
  | pick (C118, x) = x + 118
  | pick (C119, x) = x + 119
  | pick (C120, x) = x + 120
  | pick (C121, x) = x + 121
  | pick (C122, x) = x + 122
  | pick (C123, x) = x + 123
  | pick (C124, x) = x + 124
  | pick (C125, x) = x + 125
  | pick (C126, x) = x + 126
  | pick (C127, x) = x + 127
  | pick (C128, x) = x + 128
  | pick (C129, x) = x + 129
  | pick (C130, x) = x + 130
  | pick (C131, x) = x + 131
  | pick (C132, x) = x + 132
  | pick (C133, x) = x + 133
  | pick (C134, x) = x + 134
  | pick (C135, x) = x + 135
  | pick (C136, x) = x + 136
  | pick (C137, x) = x + 137
  | pick (C138, x) = x + 138
  | pick (C139, x) = x + 139
  | pick (C140, x) = x + 140
  | pick (C141, x) = x + 141
  | pick (C142, x) = x + 142
  | pick (C143, x) = x + 143
  | pick (C144, x) = x + 144
  | pick (C145, x) = x + 145
  | pick (C146, x) = x + 146
  | pick (C147, x) = x + 147
  | pick (C148, x) = x + 148
  | pick (C149, x) = x + 149
  | pick (C150, x) = x + 150
  | pick (C151, x) = x + 151
  | pick (C152, x) = x + 152
  | pick (C153, x) = x + 153
  | pick (C154, x) = x + 154
  | pick (C155, x) = x + 155
  | pick (C156, x) = x + 156
  | pick (C157, x) = x + 157
  | pick (C158, x) = x + 158
  | pick (C159, x) = x + 159
  | pick (C160, x) = x + 160
  | pick (C161, x) = x + 161
  | pick (C162, x) = x + 162
  | pick (C163, x) = x + 163
  | pick (C164, x) = x + 164
  | pick (C165, x) = x + 165
  | pick (C166, x) = x + 166
  | pick (C167, x) = x + 167
  | pick (C168, x) = x + 168
  | pick (C169, x) = x + 169
  | pick (C170, x) = x + 170
  | pick (C171, x) = x + 171
  | pick (C172, x) = x + 172
  | pick (C173, x) = x + 173
  | pick (C174, x) = x + 174
  | pick (C175, x) = x + 175
  | pick (C176, x) = x + 176
  | pick (C177, x) = x + 177
  | pick (C178, x) = x + 178
  | pick (C179, x) = x + 179
  | pick (C180, x) = x + 180
  | pick (C181, x) = x + 181
  | pick (C182, x) = x + 182
  | pick (C183, x) = x + 183
  | pick (C184, x) = x + 184
  | pick (C185, x) = x + 185
  | pick (C186, x) = x + 186
  | pick (C187, x) = x + 187
  | pick (C188, x) = x + 188
  | pick (C189, x) = x + 189
  | pick (C190, x) = x + 190
  | pick (C191, x) = x + 191
  | pick (C192, x) = x + 192
  | pick (C193, x) = x + 193
  | pick (C194, x) = x + 194
  | pick (C195, x) = x + 195
  | pick (C196, x) = x + 196
  | pick (C197, x) = x + 197
  | pick (C198, x) = x + 198
  | pick (C199, x) = x + 199
  | pick (C200, x) = x + 200
  | pick (C201, x) = x + 201
  | pick (C202, x) = x + 202
  | pick (C203, x) = x + 203
  | pick (C204, x) = x + 204
  | pick (C205, x) = x + 205
  | pick (C206, x) = x + 206
  | pick (C207, x) = x + 207
  | pick (C208, x) = x + 208
  | pick (C209, x) = x + 209
  | pick (C210, x) = x + 210
  | pick (C211, x) = x + 211
  | pick (C212, x) = x + 212
  | pick (C213, x) = x + 213
  | pick (C214, x) = x + 214
  | pick (C215, x) = x + 215
  | pick (C216, x) = x + 216
  | pick (C217, x) = x + 217
  | pick (C218, x) = x + 218
  | pick (C219, x) = x + 219
  | pick (C220, x) = x + 220
  | pick (C221, x) = x + 221
  | pick (C222, x) = x + 222
  | pick (C223, x) = x + 223
  | pick (C224, x) = x + 224
  | pick (C225, x) = x + 225
  | pick (C226, x) = x + 226
  | pick (C227, x) = x + 227
  | pick (C228, x) = x + 228
  | pick (C229, x) = x + 229
  | pick (C230, x) = x + 230
  | pick (C231, x) = x + 231
  | pick (C232, x) = x + 232
  | pick (C233, x) = x + 233
  | pick (C234, x) = x + 234
  | pick (C235, x) = x + 235
  | pick (C236, x) = x + 236
  | pick (C237, x) = x + 237
  | pick (C238, x) = x + 238
  | pick (C239, x) = x + 239
  | pick (C240, x) = x + 240
  | pick (C241, x) = x + 241
  | pick (C242, x) = x + 242
  | pick (C243, x) = x + 243
  | pick (C244, x) = x + 244
  | pick (C245, x) = x + 245
  | pick (C246, x) = x + 246
  | pick (C247, x) = x + 247
  | pick (C248, x) = x + 248
  | pick (C249, x) = x + 249
  | pick (C250, x) = x + 250
  | pick (C251, x) = x + 251
  | pick (C252, x) = x + 252
  | pick (C253, x) = x + 253
  | pick (C254, x) = x + 254
  | pick (C255, x) = x + 255
  | pick (C256, x) = x + 256
  | pick (C257, x) = x + 257
  | pick (C258, x) = x + 258
  | pick (C259, x) = x + 259
  | pick (C260, x) = x + 260
  | pick (C261, x) = x + 261
  | pick (C262, x) = x + 262
  | pick (C263, x) = x + 263
  | pick (C264, x) = x + 264
  | pick (C265, x) = x + 265
  | pick (C266, x) = x + 266
  | pick (C267, x) = x + 267
  | pick (C268, x) = x + 268
  | pick (C269, x) = x + 269
  | pick (C270, x) = x + 270
  | pick (C271, x) = x + 271
  | pick (C272, x) = x + 272
  | pick (C273, x) = x + 273
  | pick (C274, x) = x + 274
  | pick (C275, x) = x + 275
  | pick (C276, x) = x + 276
  | pick (C277, x) = x + 277
  | pick (C278, x) = x + 278
  | pick (C279, x) = x + 279
  | pick (C280, x) = x + 280
  | pick (C281, x) = x + 281
  | pick (C282, x) = x + 282
  | pick (C283, x) = x + 283
  | pick (C284, x) = x + 284
  | pick (C285, x) = x + 285
  | pick (C286, x) = x + 286
  | pick (C287, x) = x + 287
  | pick (C288, x) = x + 288
  | pick (C289, x) = x + 289
  | pick (C290, x) = x + 290
  | pick (C291, x) = x + 291
  | pick (C292, x) = x + 292
  | pick (C293, x) = x + 293
  | pick (C294, x) = x + 294
  | pick (C295, x) = x + 295
  | pick (C296, x) = x + 296
  | pick (C297, x) = x + 297
  | pick (C298, x) = x + 298
  | pick (C299, x) = x + 299
  | pick (C300, x) = x + 300
  | pick (C301, x) = x + 301
  | pick (C302, x) = x + 302
  | pick (C303, x) = x + 303
  | pick (C304, x) = x + 304
  | pick (C305, x) = x + 305
  | pick (C306, x) = x + 306
  | pick (C307, x) = x + 307
  | pick (C308, x) = x + 308
  | pick (C309, x) = x + 309
  | pick (C310, x) = x + 310
  | pick (C311, x) = x + 311
  | pick (C312, x) = x + 312
  | pick (C313, x) = x + 313
  | pick (C314, x) = x + 314
  | pick (C315, x) = x + 315
  | pick (C316, x) = x + 316
  | pick (C317, x) = x + 317
  | pick (C318, x) = x + 318
  | pick (C319, x) = x + 319
  | pick (C320, x) = x + 320
  | pick (C321, x) = x + 321
  | pick (C322, x) = x + 322
  | pick (C323, x) = x + 323
  | pick (C324, x) = x + 324
  | pick (C325, x) = x + 325
  | pick (C326, x) = x + 326
  | pick (C327, x) = x + 327
  | pick (C328, x) = x + 328
  | pick (C329, x) = x + 329
  | pick (C330, x) = x + 330
  | pick (C331, x) = x + 331
  | pick (C332, x) = x + 332
  | pick (C333, x) = x + 333
  | pick (C334, x) = x + 334
  | pick (C335, x) = x + 335
  | pick (C336, x) = x + 336
  | pick (C337, x) = x + 337
  | pick (C338, x) = x + 338
  | pick (C339, x) = x + 339
  | pick (C340, x) = x + 340
  | pick (C341, x) = x + 341
  | pick (C342, x) = x + 342
  | pick (C343, x) = x + 343
  | pick (C344, x) = x + 344
  | pick (C345, x) = x + 345
  | pick (C346, x) = x + 346
  | pick (C347, x) = x + 347
  | pick (C348, x) = x + 348
  | pick (C349, x) = x + 349
  | pick (C350, x) = x + 350
  | pick (C351, x) = x + 351
  | pick (C352, x) = x + 352
  | pick (C353, x) = x + 353
  | pick (C354, x) = x + 354
  | pick (C355, x) = x + 355
  | pick (C356, x) = x + 356
  | pick (C357, x) = x + 357
  | pick (C358, x) = x + 358
  | pick (C359, x) = x + 359
  | pick (C360, x) = x + 360
  | pick (C361, x) = x + 361
  | pick (C362, x) = x + 362
  | pick (C363, x) = x + 363
  | pick (C364, x) = x + 364
  | pick (C365, x) = x + 365
  | pick (C366, x) = x + 366
  | pick (C367, x) = x + 367
  | pick (C368, x) = x + 368
  | pick (C369, x) = x + 369
  | pick (C370, x) = x + 370
  | pick (C371, x) = x + 371
  | pick (C372, x) = x + 372
  | pick (C373, x) = x + 373
  | pick (C374, x) = x + 374
  | pick (C375, x) = x + 375
  | pick (C376, x) = x + 376
  | pick (C377, x) = x + 377
  | pick (C378, x) = x + 378
  | pick (C379, x) = x + 379
  | pick (C380, x) = x + 380
  | pick (C381, x) = x + 381
  | pick (C382, x) = x + 382
  | pick (C383, x) = x + 383
  | pick (C384, x) = x + 384
  | pick (C385, x) = x + 385
  | pick (C386, x) = x + 386
  | pick (C387, x) = x + 387
  | pick (C388, x) = x + 388
  | pick (C389, x) = x + 389
  | pick (C390, x) = x + 390
  | pick (C391, x) = x + 391
  | pick (C392, x) = x + 392
  | pick (C393, x) = x + 393
  | pick (C394, x) = x + 394
  | pick (C395, x) = x + 395
  | pick (C396, x) = x + 396
  | pick (C397, x) = x + 397
  | pick (C398, x) = x + 398
  | pick (C399, x) = x + 399
  | pick (C400, x) = x + 400
  | pick (C401, x) = x + 401
  | pick (C402, x) = x + 402
  | pick (C403, x) = x + 403
  | pick (C404, x) = x + 404
  | pick (C405, x) = x + 405
  | pick (C406, x) = x + 406
  | pick (C407, x) = x + 407
  | pick (C408, x) = x + 408
  | pick (C409, x) = x + 409
  | pick (C410, x) = x + 410
  | pick (C411, x) = x + 411
  | pick (C412, x) = x + 412
  | pick (C413, x) = x + 413
  | pick (C414, x) = x + 414
  | pick (C415, x) = x + 415
  | pick (C416, x) = x + 416
  | pick (C417, x) = x + 417
  | pick (C418, x) = x + 418
  | pick (C419, x) = x + 419
  | pick (C420, x) = x + 420
  | pick (C421, x) = x + 421
  | pick (C422, x) = x + 422
  | pick (C423, x) = x + 423
  | pick (C424, x) = x + 424
  | pick (C425, x) = x + 425
  | pick (C426, x) = x + 426
  | pick (C427, x) = x + 427
  | pick (C428, x) = x + 428
  | pick (C429, x) = x + 429
  | pick (C430, x) = x + 430
  | pick (C431, x) = x + 431
  | pick (C432, x) = x + 432
  | pick (C433, x) = x + 433
  | pick (C434, x) = x + 434
  | pick (C435, x) = x + 435
  | pick (C436, x) = x + 436
  | pick (C437, x) = x + 437
  | pick (C438, x) = x + 438
  | pick (C439, x) = x + 439
  | pick (C440, x) = x + 440
  | pick (C441, x) = x + 441
  | pick (C442, x) = x + 442
  | pick (C443, x) = x + 443
  | pick (C444, x) = x + 444
  | pick (C445, x) = x + 445
  | pick (C446, x) = x + 446
  | pick (C447, x) = x + 447
  | pick (C448, x) = x + 448
  | pick (C449, x) = x + 449
  | pick (C450, x) = x + 450
  | pick (C451, x) = x + 451
  | pick (C452, x) = x + 452
  | pick (C453, x) = x + 453
  | pick (C454, x) = x + 454
  | pick (C455, x) = x + 455
  | pick (C456, x) = x + 456
  | pick (C457, x) = x + 457
  | pick (C458, x) = x + 458
  | pick (C459, x) = x + 459
  | pick (C460, x) = x + 460
  | pick (C461, x) = x + 461
  | pick (C462, x) = x + 462
  | pick (C463, x) = x + 463
  | pick (C464, x) = x + 464
  | pick (C465, x) = x + 465
  | pick (C466, x) = x + 466
  | pick (C467, x) = x + 467
  | pick (C468, x) = x + 468
  | pick (C469, x) = x + 469
  | pick (C470, x) = x + 470
  | pick (C471, x) = x + 471
  | pick (C472, x) = x + 472
  | pick (C473, x) = x + 473
  | pick (C474, x) = x + 474
  | pick (C475, x) = x + 475
  | pick (C476, x) = x + 476
  | pick (C477, x) = x + 477
  | pick (C478, x) = x + 478
  | pick (C479, x) = x + 479
  | pick (C480, x) = x + 480
  | pick (C481, x) = x + 481
  | pick (C482, x) = x + 482
  | pick (C483, x) = x + 483
  | pick (C484, x) = x + 484
  | pick (C485, x) = x + 485
  | pick (C486, x) = x + 486
  | pick (C487, x) = x + 487
  | pick (C488, x) = x + 488
  | pick (C489, x) = x + 489
  | pick (C490, x) = x + 490
  | pick (C491, x) = x + 491
  | pick (C492, x) = x + 492
  | pick (C493, x) = x + 493
  | pick (C494, x) = x + 494
  | pick (C495, x) = x + 495
  | pick (C496, x) = x + 496
  | pick (C497, x) = x + 497
  | pick (C498, x) = x + 498
  | pick (C499, x) = x + 499
  | pick (C500, x) = x + 500
  | pick (C501, x) = x + 501
  | pick (C502, x) = x + 502
  | pick (C503, x) = x + 503
  | pick (C504, x) = x + 504
  | pick (C505, x) = x + 505
  | pick (C506, x) = x + 506
  | pick (C507, x) = x + 507
  | pick (C508, x) = x + 508
  | pick (C509, x) = x + 509
  | pick (C510, x) = x + 510
  | pick (C511, x) = x + 511
  | pick (C512, x) = x + 512
  | pick (C513, x) = x + 513
  | pick (C514, x) = x + 514
  | pick (C515, x) = x + 515
  | pick (C516, x) = x + 516
  | pick (C517, x) = x + 517
  | pick (C518, x) = x + 518
  | pick (C519, x) = x + 519
  | pick (C520, x) = x + 520
  | pick (C521, x) = x + 521
  | pick (C522, x) = x + 522
  | pick (C523, x) = x + 523
  | pick (C524, x) = x + 524
  | pick (C525, x) = x + 525
  | pick (C526, x) = x + 526
  | pick (C527, x) = x + 527
  | pick (C528, x) = x + 528
  | pick (C529, x) = x + 529
  | pick (C530, x) = x + 530
  | pick (C531, x) = x + 531
  | pick (C532, x) = x + 532
  | pick (C533, x) = x + 533
  | pick (C534, x) = x + 534
  | pick (C535, x) = x + 535
  | pick (C536, x) = x + 536
  | pick (C537, x) = x + 537
  | pick (C538, x) = x + 538
  | pick (C539, x) = x + 539
  | pick (C540, x) = x + 540
  | pick (C541, x) = x + 541
  | pick (C542, x) = x + 542
  | pick (C543, x) = x + 543
  | pick (C544, x) = x + 544
  | pick (C545, x) = x + 545
  | pick (C546, x) = x + 546
  | pick (C547, x) = x + 547
  | pick (C548, x) = x + 548
  | pick (C549, x) = x + 549
  | pick (C550, x) = x + 550
  | pick (C551, x) = x + 551
  | pick (C552, x) = x + 552
  | pick (C553, x) = x + 553
  | pick (C554, x) = x + 554
  | pick (C555, x) = x + 555
  | pick (C556, x) = x + 556
  | pick (C557, x) = x + 557
  | pick (C558, x) = x + 558
  | pick (C559, x) = x + 559
  | pick (C560, x) = x + 560
  | pick (C561, x) = x + 561
  | pick (C562, x) = x + 562
  | pick (C563, x) = x + 563
  | pick (C564, x) = x + 564
  | pick (C565, x) = x + 565
  | pick (C566, x) = x + 566
  | pick (C567, x) = x + 567
  | pick (C568, x) = x + 568
  | pick (C569, x) = x + 569
  | pick (C570, x) = x + 570
  | pick (C571, x) = x + 571
  | pick (C572, x) = x + 572
  | pick (C573, x) = x + 573
  | pick (C574, x) = x + 574
  | pick (C575, x) = x + 575
  | pick (C576, x) = x + 576
  | pick (C577, x) = x + 577
  | pick (C578, x) = x + 578
  | pick (C579, x) = x + 579
  | pick (C580, x) = x + 580
  | pick (C581, x) = x + 581
  | pick (C582, x) = x + 582
  | pick (C583, x) = x + 583
  | pick (C584, x) = x + 584
  | pick (C585, x) = x + 585
  | pick (C586, x) = x + 586
  | pick (C587, x) = x + 587
  | pick (C588, x) = x + 588
  | pick (C589, x) = x + 589
  | pick (C590, x) = x + 590
  | pick (C591, x) = x + 591
  | pick (C592, x) = x + 592
  | pick (C593, x) = x + 593
  | pick (C594, x) = x + 594
  | pick (C595, x) = x + 595
  | pick (C596, x) = x + 596
  | pick (C597, x) = x + 597
  | pick (C598, x) = x + 598
  | pick (C599, x) = x + 599
  | pick (C600, x) = x + 600
  | pick (C601, x) = x + 601
  | pick (C602, x) = x + 602
  | pick (C603, x) = x + 603
  | pick (C604, x) = x + 604
  | pick (C605, x) = x + 605
  | pick (C606, x) = x + 606
  | pick (C607, x) = x + 607
  | pick (C608, x) = x + 608
  | pick (C609, x) = x + 609
  | pick (C610, x) = x + 610
  | pick (C611, x) = x + 611
  | pick (C612, x) = x + 612
  | pick (C613, x) = x + 613
  | pick (C614, x) = x + 614
  | pick (C615, x) = x + 615
  | pick (C616, x) = x + 616
  | pick (C617, x) = x + 617
  | pick (C618, x) = x + 618
  | pick (C619, x) = x + 619
  | pick (C620, x) = x + 620
  | pick (C621, x) = x + 621
  | pick (C622, x) = x + 622
  | pick (C623, x) = x + 623
  | pick (C624, x) = x + 624
  | pick (C625, x) = x + 625
  | pick (C626, x) = x + 626
  | pick (C627, x) = x + 627
  | pick (C628, x) = x + 628
  | pick (C629, x) = x + 629
  | pick (C630, x) = x + 630
  | pick (C631, x) = x + 631
  | pick (C632, x) = x + 632
  | pick (C633, x) = x + 633
  | pick (C634, x) = x + 634
  | pick (C635, x) = x + 635
  | pick (C636, x) = x + 636
  | pick (C637, x) = x + 637
  | pick (C638, x) = x + 638
  | pick (C639, x) = x + 639
  | pick (C640, x) = x + 640
  | pick (C641, x) = x + 641
  | pick (C642, x) = x + 642
  | pick (C643, x) = x + 643
  | pick (C644, x) = x + 644
  | pick (C645, x) = x + 645
  | pick (C646, x) = x + 646
  | pick (C647, x) = x + 647
  | pick (C648, x) = x + 648
  | pick (C649, x) = x + 649
  | pick (C650, x) = x + 650
  | pick (C651, x) = x + 651
  | pick (C652, x) = x + 652
  | pick (C653, x) = x + 653
  | pick (C654, x) = x + 654
  | pick (C655, x) = x + 655
  | pick (C656, x) = x + 656
  | pick (C657, x) = x + 657
  | pick (C658, x) = x + 658
  | pick (C659, x) = x + 659
  | pick (C660, x) = x + 660
  | pick (C661, x) = x + 661
  | pick (C662, x) = x + 662
  | pick (C663, x) = x + 663
  | pick (C664, x) = x + 664
  | pick (C665, x) = x + 665
  | pick (C666, x) = x + 666
  | pick (C667, x) = x + 667
  | pick (C668, x) = x + 668
  | pick (C669, x) = x + 669
  | pick (C670, x) = x + 670
  | pick (C671, x) = x + 671
  | pick (C672, x) = x + 672
  | pick (C673, x) = x + 673
  | pick (C674, x) = x + 674
  | pick (C675, x) = x + 675
  | pick (C676, x) = x + 676
  | pick (C677, x) = x + 677
  | pick (C678, x) = x + 678
  | pick (C679, x) = x + 679
  | pick (C680, x) = x + 680
  | pick (C681, x) = x + 681
  | pick (C682, x) = x + 682
  | pick (C683, x) = x + 683
  | pick (C684, x) = x + 684
  | pick (C685, x) = x + 685
  | pick (C686, x) = x + 686
  | pick (C687, x) = x + 687
  | pick (C688, x) = x + 688
  | pick (C689, x) = x + 689
  | pick (C690, x) = x + 690
  | pick (C691, x) = x + 691
  | pick (C692, x) = x + 692
  | pick (C693, x) = x + 693
  | pick (C694, x) = x + 694
  | pick (C695, x) = x + 695
  | pick (C696, x) = x + 696
  | pick (C697, x) = x + 697
  | pick (C698, x) = x + 698
  | pick (C699, x) = x + 699
  | pick (C700, x) = x + 700
  | pick (C701, x) = x + 701
  | pick (C702, x) = x + 702
  | pick (C703, x) = x + 703
  | pick (C704, x) = x + 704
  | pick (C705, x) = x + 705
  | pick (C706, x) = x + 706
  | pick (C707, x) = x + 707
  | pick (C708, x) = x + 708
  | pick (C709, x) = x + 709
  | pick (C710, x) = x + 710
  | pick (C711, x) = x + 711
  | pick (C712, x) = x + 712
  | pick (C713, x) = x + 713
  | pick (C714, x) = x + 714
  | pick (C715, x) = x + 715
  | pick (C716, x) = x + 716
  | pick (C717, x) = x + 717
  | pick (C718, x) = x + 718
  | pick (C719, x) = x + 719
  | pick (C720, x) = x + 720
  | pick (C721, x) = x + 721
  | pick (C722, x) = x + 722
  | pick (C723, x) = x + 723
  | pick (C724, x) = x + 724
  | pick (C725, x) = x + 725
  | pick (C726, x) = x + 726
  | pick (C727, x) = x + 727
  | pick (C728, x) = x + 728
  | pick (C729, x) = x + 729
  | pick (C730, x) = x + 730
  | pick (C731, x) = x + 731
  | pick (C732, x) = x + 732
  | pick (C733, x) = x + 733
  | pick (C734, x) = x + 734
  | pick (C735, x) = x + 735
  | pick (C736, x) = x + 736
  | pick (C737, x) = x + 737
  | pick (C738, x) = x + 738
  | pick (C739, x) = x + 739
  | pick (C740, x) = x + 740
  | pick (C741, x) = x + 741
  | pick (C742, x) = x + 742
  | pick (C743, x) = x + 743
  | pick (C744, x) = x + 744
  | pick (C745, x) = x + 745
  | pick (C746, x) = x + 746
  | pick (C747, x) = x + 747
  | pick (C748, x) = x + 748
  | pick (C749, x) = x + 749
  | pick (C750, x) = x + 750
  | pick (C751, x) = x + 751
  | pick (C752, x) = x + 752
  | pick (C753, x) = x + 753
  | pick (C754, x) = x + 754
  | pick (C755, x) = x + 755
  | pick (C756, x) = x + 756
  | pick (C757, x) = x + 757
  | pick (C758, x) = x + 758
  | pick (C759, x) = x + 759
  | pick (C760, x) = x + 760
  | pick (C761, x) = x + 761
  | pick (C762, x) = x + 762
  | pick (C763, x) = x + 763
  | pick (C764, x) = x + 764
  | pick (C765, x) = x + 765
  | pick (C766, x) = x + 766
  | pick (C767, x) = x + 767
  | pick (C768, x) = x + 768
  | pick (C769, x) = x + 769
  | pick (C770, x) = x + 770
  | pick (C771, x) = x + 771
  | pick (C772, x) = x + 772
  | pick (C773, x) = x + 773
  | pick (C774, x) = x + 774
  | pick (C775, x) = x + 775
  | pick (C776, x) = x + 776
  | pick (C777, x) = x + 777
  | pick (C778, x) = x + 778
  | pick (C779, x) = x + 779
  | pick (C780, x) = x + 780
  | pick (C781, x) = x + 781
  | pick (C782, x) = x + 782
  | pick (C783, x) = x + 783
  | pick (C784, x) = x + 784
  | pick (C785, x) = x + 785
  | pick (C786, x) = x + 786
  | pick (C787, x) = x + 787
  | pick (C788, x) = x + 788
  | pick (C789, x) = x + 789
  | pick (C790, x) = x + 790
  | pick (C791, x) = x + 791
  | pick (C792, x) = x + 792
  | pick (C793, x) = x + 793
  | pick (C794, x) = x + 794
  | pick (C795, x) = x + 795
  | pick (C796, x) = x + 796
  | pick (C797, x) = x + 797
  | pick (C798, x) = x + 798
  | pick (C799, x) = x + 799
  | pick (C800, x) = x + 800
  | pick (C801, x) = x + 801
  | pick (C802, x) = x + 802
  | pick (C803, x) = x + 803
  | pick (C804, x) = x + 804
  | pick (C805, x) = x + 805
  | pick (C806, x) = x + 806
  | pick (C807, x) = x + 807
  | pick (C808, x) = x + 808
  | pick (C809, x) = x + 809
  | pick (C810, x) = x + 810
  | pick (C811, x) = x + 811
  | pick (C812, x) = x + 812
  | pick (C813, x) = x + 813
  | pick (C814, x) = x + 814
  | pick (C815, x) = x + 815
  | pick (C816, x) = x + 816
  | pick (C817, x) = x + 817
  | pick (C818, x) = x + 818
  | pick (C819, x) = x + 819
  | pick (C820, x) = x + 820
  | pick (C821, x) = x + 821
  | pick (C822, x) = x + 822
  | pick (C823, x) = x + 823
  | pick (C824, x) = x + 824
  | pick (C825, x) = x + 825
  | pick (C826, x) = x + 826
  | pick (C827, x) = x + 827
  | pick (C828, x) = x + 828
  | pick (C829, x) = x + 829
  | pick (C830, x) = x + 830
  | pick (C831, x) = x + 831
  | pick (C832, x) = x + 832
  | pick (C833, x) = x + 833
  | pick (C834, x) = x + 834
  | pick (C835, x) = x + 835
  | pick (C836, x) = x + 836
  | pick (C837, x) = x + 837
  | pick (C838, x) = x + 838
  | pick (C839, x) = x + 839
  | pick (C840, x) = x + 840
  | pick (C841, x) = x + 841
  | pick (C842, x) = x + 842
  | pick (C843, x) = x + 843
  | pick (C844, x) = x + 844
  | pick (C845, x) = x + 845
  | pick (C846, x) = x + 846
  | pick (C847, x) = x + 847
  | pick (C848, x) = x + 848
  | pick (C849, x) = x + 849
  | pick (C850, x) = x + 850
  | pick (C851, x) = x + 851
  | pick (C852, x) = x + 852
  | pick (C853, x) = x + 853
  | pick (C854, x) = x + 854
  | pick (C855, x) = x + 855
  | pick (C856, x) = x + 856
  | pick (C857, x) = x + 857
  | pick (C858, x) = x + 858
  | pick (C859, x) = x + 859
  | pick (C860, x) = x + 860
  | pick (C861, x) = x + 861
  | pick (C862, x) = x + 862
  | pick (C863, x) = x + 863
  | pick (C864, x) = x + 864
  | pick (C865, x) = x + 865
  | pick (C866, x) = x + 866
  | pick (C867, x) = x + 867
  | pick (C868, x) = x + 868
  | pick (C869, x) = x + 869
  | pick (C870, x) = x + 870
  | pick (C871, x) = x + 871
  | pick (C872, x) = x + 872
  | pick (C873, x) = x + 873
  | pick (C874, x) = x + 874
  | pick (C875, x) = x + 875
  | pick (C876, x) = x + 876
  | pick (C877, x) = x + 877
  | pick (C878, x) = x + 878
  | pick (C879, x) = x + 879
  | pick (C880, x) = x + 880
  | pick (C881, x) = x + 881
  | pick (C882, x) = x + 882
  | pick (C883, x) = x + 883
  | pick (C884, x) = x + 884
  | pick (C885, x) = x + 885
  | pick (C886, x) = x + 886
  | pick (C887, x) = x + 887
  | pick (C888, x) = x + 888
  | pick (C889, x) = x + 889
  | pick (C890, x) = x + 890
  | pick (C891, x) = x + 891
  | pick (C892, x) = x + 892
  | pick (C893, x) = x + 893
  | pick (C894, x) = x + 894
  | pick (C895, x) = x + 895
  | pick (C896, x) = x + 896
  | pick (C897, x) = x + 897
  | pick (C898, x) = x + 898
  | pick (C899, x) = x + 899
  | pick (C900, x) = x + 900
  | pick (C901, x) = x + 901
  | pick (C902, x) = x + 902
  | pick (C903, x) = x + 903
  | pick (C904, x) = x + 904
  | pick (C905, x) = x + 905
  | pick (C906, x) = x + 906
  | pick (C907, x) = x + 907
  | pick (C908, x) = x + 908
  | pick (C909, x) = x + 909
  | pick (C910, x) = x + 910
  | pick (C911, x) = x + 911
  | pick (C912, x) = x + 912
  | pick (C913, x) = x + 913
  | pick (C914, x) = x + 914
  | pick (C915, x) = x + 915
  | pick (C916, x) = x + 916
  | pick (C917, x) = x + 917
  | pick (C918, x) = x + 918
  | pick (C919, x) = x + 919
  | pick (C920, x) = x + 920
  | pick (C921, x) = x + 921
  | pick (C922, x) = x + 922
  | pick (C923, x) = x + 923
  | pick (C924, x) = x + 924
  | pick (C925, x) = x + 925
  | pick (C926, x) = x + 926
  | pick (C927, x) = x + 927
  | pick (C928, x) = x + 928
  | pick (C929, x) = x + 929
  | pick (C930, x) = x + 930
  | pick (C931, x) = x + 931
  | pick (C932, x) = x + 932
  | pick (C933, x) = x + 933
  | pick (C934, x) = x + 934
  | pick (C935, x) = x + 935
  | pick (C936, x) = x + 936
  | pick (C937, x) = x + 937
  | pick (C938, x) = x + 938
  | pick (C939, x) = x + 939
  | pick (C940, x) = x + 940
  | pick (C941, x) = x + 941
  | pick (C942, x) = x + 942
  | pick (C943, x) = x + 943
  | pick (C944, x) = x + 944
  | pick (C945, x) = x + 945
  | pick (C946, x) = x + 946
  | pick (C947, x) = x + 947
  | pick (C948, x) = x + 948
  | pick (C949, x) = x + 949
  | pick (C950, x) = x + 950
  | pick (C951, x) = x + 951
  | pick (C952, x) = x + 952
  | pick (C953, x) = x + 953
  | pick (C954, x) = x + 954
  | pick (C955, x) = x + 955
  | pick (C956, x) = x + 956
  | pick (C957, x) = x + 957
  | pick (C958, x) = x + 958
  | pick (C959, x) = x + 959
  | pick (C960, x) = x + 960
  | pick (C961, x) = x + 961
  | pick (C962, x) = x + 962
  | pick (C963, x) = x + 963
  | pick (C964, x) = x + 964
  | pick (C965, x) = x + 965
  | pick (C966, x) = x + 966
  | pick (C967, x) = x + 967
  | pick (C968, x) = x + 968
  | pick (C969, x) = x + 969
  | pick (C970, x) = x + 970
  | pick (C971, x) = x + 971
  | pick (C972, x) = x + 972
  | pick (C973, x) = x + 973
  | pick (C974, x) = x + 974
  | pick (C975, x) = x + 975
  | pick (C976, x) = x + 976
  | pick (C977, x) = x + 977
  | pick (C978, x) = x + 978
  | pick (C979, x) = x + 979
  | pick (C980, x) = x + 980
  | pick (C981, x) = x + 981
  | pick (C982, x) = x + 982
  | pick (C983, x) = x + 983
  | pick (C984, x) = x + 984
  | pick (C985, x) = x + 985
  | pick (C986, x) = x + 986
  | pick (C987, x) = x + 987
  | pick (C988, x) = x + 988
  | pick (C989, x) = x + 989
  | pick (C990, x) = x + 990
  | pick (C991, x) = x + 991
  | pick (C992, x) = x + 992
  | pick (C993, x) = x + 993
  | pick (C994, x) = x + 994
  | pick (C995, x) = x + 995
  | pick (C996, x) = x + 996
  | pick (C997, x) = x + 997
  | pick (C998, x) = x + 998
  | pick (C999, x) = x + 999
fun index (r : {con : t, n : int}) =
  case r of
    {con = C0, n} => n
  | {con = C1, n} => n + 1
  | {con = C2, n} => n + 2
  | {con = C3, n} => n + 3
  | {con = C4, n} => n + 4
  | {con = C5, n} => n + 5
  | {con = C6, n} => n + 6
  | {con = C7, n} => n + 7
  | {con = C8, n} => n + 8
  | {con = C9, n} => n + 9
  | {con = C10, n} => n + 10
  | {con = C11, n} => n + 11
  | {con = C12, n} => n + 12
  | {con = C13, n} => n + 13
  | {con = C14, n} => n + 14
  | {con = C15, n} => n + 15
  | {con = C16, n} => n + 16
  | {con = C17, n} => n + 17
  | {con = C18, n} => n + 18
  | {con = C19, n} => n + 19
  | {con = C20, n} => n + 20
  | {con = C21, n} => n + 21
  | {con = C22, n} => n + 22
  | {con = C23, n} => n + 23
  | {con = C24, n} => n + 24
  | {con = C25, n} => n + 25
  | {con = C26, n} => n + 26
  | {con = C27, n} => n + 27
  | {con = C28, n} => n + 28
  | {con = C29, n} => n + 29
  | {con = C30, n} => n + 30
  | {con = C31, n} => n + 31
  | {con = C32, n} => n + 32
  | {con = C33, n} => n + 33
  | {con = C34, n} => n + 34
  | {con = C35, n} => n + 35
  | {con = C36, n} => n + 36
  | {con = C37, n} => n + 37
  | {con = C38, n} => n + 38
  | {con = C39, n} => n + 39
  | {con = C40, n} => n + 40
  | {con = C41, n} => n + 41
  | {con = C42, n} => n + 42
  | {con = C43, n} => n + 43
  | {con = C44, n} => n + 44
  | {con = C45, n} => n + 45
  | {con = C46, n} => n + 46
  | {con = C47, n} => n + 47
  | {con = C48, n} => n + 48
  | {con = C49, n} => n + 49
  | {con = C50, n} => n + 50
  | {con = C51, n} => n + 51
  | {con = C52, n} => n + 52
  | {con = C53, n} => n + 53
  | {con = C54, n} => n + 54
  | {con = C55, n} => n + 55
  | {con = C56, n} => n + 56
  | {con = C57, n} => n + 57
  | {con = C58, n} => n + 58
  | {con = C59, n} => n + 59
  | {con = C60, n} => n + 60
  | {con = C61, n} => n + 61
  | {con = C62, n} => n + 62
  | {con = C63, n} => n + 63
  | {con = C64, n} => n + 64
  | {con = C65, n} => n + 65
  | {con = C66, n} => n + 66
  | {con = C67, n} => n + 67
  | {con = C68, n} => n + 68
  | {con = C69, n} => n + 69
  | {con = C70, n} => n + 70
  | {con = C71, n} => n + 71
  | {con = C72, n} => n + 72
  | {con = C73, n} => n + 73
  | {con = C74, n} => n + 74
  | {con = C75, n} => n + 75
  | {con = C76, n} => n + 76
  | {con = C77, n} => n + 77
  | {con = C78, n} => n + 78
  | {con = C79, n} => n + 79
  | {con = C80, n} => n + 80
  | {con = C81, n} => n + 81
  | {con = C82, n} => n + 82
  | {con = C83, n} => n + 83
  | {con = C84, n} => n + 84
  | {con = C85, n} => n + 85
  | {con = C86, n} => n + 86
  | {con = C87, n} => n + 87
  | {con = C88, n} => n + 88
  | {con = C89, n} => n + 89
  | {con = C90, n} => n + 90
  | {con = C91, n} => n + 91
  | {con = C92, n} => n + 92
  | {con = C93, n} => n + 93
  | {con = C94, n} => n + 94
  | {con = C95, n} => n + 95
  | {con = C96, n} => n + 96
  | {con = C97, n} => n + 97
  | {con = C98, n} => n + 98
  | {con = C99, n} => n + 99
  | {con = C100, n} => n + 100
  | {con = C101, n} => n + 101
  | {con = C102, n} => n + 102
  | {con = C103, n} => n + 103
  | {con = C104, n} => n + 104
  | {con = C105, n} => n + 105
  | {con = C106, n} => n + 106
  | {con = C107, n} => n + 107
  | {con = C108, n} => n + 108
  | {con = C109, n} => n + 109
  | {con = C110, n} => n + 110
  | {con = C111, n} => n + 111
  | {con = C112, n} => n + 112
  | {con = C113, n} => n + 113
  | {con = C114, n} => n + 114
  | {con = C115, n} => n + 115
  | {con = C116, n} => n + 116
  | {con = C117, n} => n + 117
  | {con = C118, n} => n + 118
  | {con = C119, n} => n + 119
  | {con = C120, n} => n + 120
  | {con = C121, n} => n + 121
  | {con = C122, n} => n + 122
  | {con = C123, n} => n + 123
  | {con = C124, n} => n + 124
  | {con = C125, n} => n + 125
  | {con = C126, n} => n + 126
  | {con = C127, n} => n + 127
  | {con = C128, n} => n + 128
  | {con = C129, n} => n + 129
  | {con = C130, n} => n + 130
  | {con = C131, n} => n + 131
  | {con = C132, n} => n + 132
  | {con = C133, n} => n + 133
  | {con = C134, n} => n + 134
  | {con = C135, n} => n + 135
  | {con = C136, n} => n + 136
  | {con = C137, n} => n + 137
  | {con = C138, n} => n + 138
  | {con = C139, n} => n + 139
  | {con = C140, n} => n + 140
  | {con = C141, n} => n + 141
  | {con = C142, n} => n + 142
  | {con = C143, n} => n + 143
  | {con = C144, n} => n + 144
  | {con = C145, n} => n + 145
  | {con = C146, n} => n + 146
  | {con = C147, n} => n + 147
  | {con = C148, n} => n + 148
  | {con = C149, n} => n + 149
  | {con = C150, n} => n + 150
  | {con = C151, n} => n + 151
  | {con = C152, n} => n + 152
  | {con = C153, n} => n + 153
  | {con = C154, n} => n + 154
  | {con = C155, n} => n + 155
  | {con = C156, n} => n + 156
  | {con = C157, n} => n + 157
  | {con = C158, n} => n + 158
  | {con = C159, n} => n + 159
  | {con = C160, n} => n + 160
  | {con = C161, n} => n + 161
  | {con = C162, n} => n + 162
  | {con = C163, n} => n + 163
  | {con = C164, n} => n + 164
  | {con = C165, n} => n + 165
  | {con = C166, n} => n + 166
  | {con = C167, n} => n + 167
  | {con = C168, n} => n + 168
  | {con = C169, n} => n + 169
  | {con = C170, n} => n + 170
  | {con = C171, n} => n + 171
  | {con = C172, n} => n + 172
  | {con = C173, n} => n + 173
  | {con = C174, n} => n + 174
  | {con = C175, n} => n + 175
  | {con = C176, n} => n + 176
  | {con = C177, n} => n + 177
  | {con = C178, n} => n + 178
  | {con = C179, n} => n + 179
  | {con = C180, n} => n + 180
  | {con = C181, n} => n + 181
  | {con = C182, n} => n + 182
  | {con = C183, n} => n + 183
  | {con = C184, n} => n + 184
  | {con = C185, n} => n + 185
  | {con = C186, n} => n + 186
  | {con = C187, n} => n + 187
  | {con = C188, n} => n + 188
  | {con = C189, n} => n + 189
  | {con = C190, n} => n + 190
  | {con = C191, n} => n + 191
  | {con = C192, n} => n + 192
  | {con = C193, n} => n + 193
  | {con = C194, n} => n + 194
  | {con = C195, n} => n + 195
  | {con = C196, n} => n + 196
  | {con = C197, n} => n + 197
  | {con = C198, n} => n + 198
  | {con = C199, n} => n + 199
  | {con = C200, n} => n + 200
  | {con = C201, n} => n + 201
  | {con = C202, n} => n + 202
  | {con = C203, n} => n + 203
  | {con = C204, n} => n + 204
  | {con = C205, n} => n + 205
  | {con = C206, n} => n + 206
  | {con = C207, n} => n + 207
  | {con = C208, n} => n + 208
  | {con = C209, n} => n + 209
  | {con = C210, n} => n + 210
  | {con = C211, n} => n + 211
  | {con = C212, n} => n + 212
  | {con = C213, n} => n + 213
  | {con = C214, n} => n + 214
  | {con = C215, n} => n + 215
  | {con = C216, n} => n + 216
  | {con = C217, n} => n + 217
  | {con = C218, n} => n + 218
  | {con = C219, n} => n + 219
  | {con = C220, n} => n + 220
  | {con = C221, n} => n + 221
  | {con = C222, n} => n + 222
  | {con = C223, n} => n + 223
  | {con = C224, n} => n + 224
  | {con = C225, n} => n + 225
  | {con = C226, n} => n + 226
  | {con = C227, n} => n + 227
  | {con = C228, n} => n + 228
  | {con = C229, n} => n + 229
  | {con = C230, n} => n + 230
  | {con = C231, n} => n + 231
  | {con = C232, n} => n + 232
  | {con = C233, n} => n + 233
  | {con = C234, n} => n + 234
  | {con = C235, n} => n + 235
  | {con = C236, n} => n + 236
  | {con = C237, n} => n + 237
  | {con = C238, n} => n + 238
  | {con = C239, n} => n + 239
  | {con = C240, n} => n + 240
  | {con = C241, n} => n + 241
  | {con = C242, n} => n + 242
  | {con = C243, n} => n + 243
  | {con = C244, n} => n + 244
  | {con = C245, n} => n + 245
  | {con = C246, n} => n + 246
  | {con = C247, n} => n + 247
  | {con = C248, n} => n + 248
  | {con = C249, n} => n + 249
  | {con = C250, n} => n + 250
  | {con = C251, n} => n + 251
  | {con = C252, n} => n + 252
  | {con = C253, n} => n + 253
  | {con = C254, n} => n + 254
  | {con = C255, n} => n + 255
  | {con = C256, n} => n + 256
  | {con = C257, n} => n + 257
  | {con = C258, n} => n + 258
  | {con = C259, n} => n + 259
  | {con = C260, n} => n + 260
  | {con = C261, n} => n + 261
  | {con = C262, n} => n + 262
  | {con = C263, n} => n + 263
  | {con = C264, n} => n + 264
  | {con = C265, n} => n + 265
  | {con = C266, n} => n + 266
  | {con = C267, n} => n + 267
  | {con = C268, n} => n + 268
  | {con = C269, n} => n + 269
  | {con = C270, n} => n + 270
  | {con = C271, n} => n + 271
  | {con = C272, n} => n + 272
  | {con = C273, n} => n + 273
  | {con = C274, n} => n + 274
  | {con = C275, n} => n + 275
  | {con = C276, n} => n + 276
  | {con = C277, n} => n + 277
  | {con = C278, n} => n + 278
  | {con = C279, n} => n + 279
  | {con = C280, n} => n + 280
  | {con = C281, n} => n + 281
  | {con = C282, n} => n + 282
  | {con = C283, n} => n + 283
  | {con = C284, n} => n + 284
  | {con = C285, n} => n + 285
  | {con = C286, n} => n + 286
  | {con = C287, n} => n + 287
  | {con = C288, n} => n + 288
  | {con = C289, n} => n + 289
  | {con = C290, n} => n + 290
  | {con = C291, n} => n + 291
  | {con = C292, n} => n + 292
  | {con = C293, n} => n + 293
  | {con = C294, n} => n + 294
  | {con = C295, n} => n + 295
  | {con = C296, n} => n + 296
  | {con = C297, n} => n + 297
  | {con = C298, n} => n + 298
  | {con = C299, n} => n + 299
  | {con = C300, n} => n + 300
  | {con = C301, n} => n + 301
  | {con = C302, n} => n + 302
  | {con = C303, n} => n + 303
  | {con = C304, n} => n + 304
  | {con = C305, n} => n + 305
  | {con = C306, n} => n + 306
  | {con = C307, n} => n + 307
  | {con = C308, n} => n + 308
  | {con = C309, n} => n + 309
  | {con = C310, n} => n + 310
  | {con = C311, n} => n + 311
  | {con = C312, n} => n + 312
  | {con = C313, n} => n + 313
  | {con = C314, n} => n + 314
  | {con = C315, n} => n + 315
  | {con = C316, n} => n + 316
  | {con = C317, n} => n + 317
  | {con = C318, n} => n + 318
  | {con = C319, n} => n + 319
  | {con = C320, n} => n + 320
  | {con = C321, n} => n + 321
  | {con = C322, n} => n + 322
  | {con = C323, n} => n + 323
  | {con = C324, n} => n + 324
  | {con = C325, n} => n + 325
  | {con = C326, n} => n + 326
  | {con = C327, n} => n + 327
  | {con = C328, n} => n + 328
  | {con = C329, n} => n + 329
  | {con = C330, n} => n + 330
  | {con = C331, n} => n + 331
  | {con = C332, n} => n + 332
  | {con = C333, n} => n + 333
  | {con = C334, n} => n + 334
  | {con = C335, n} => n + 335
  | {con = C336, n} => n + 336
  | {con = C337, n} => n + 337
  | {con = C338, n} => n + 338
  | {con = C339, n} => n + 339
  | {con = C340, n} => n + 340
  | {con = C341, n} => n + 341
  | {con = C342, n} => n + 342
  | {con = C343, n} => n + 343
  | {con = C344, n} => n + 344
  | {con = C345, n} => n + 345
  | {con = C346, n} => n + 346
  | {con = C347, n} => n + 347
  | {con = C348, n} => n + 348
  | {con = C349, n} => n + 349
  | {con = C350, n} => n + 350
  | {con = C351, n} => n + 351
  | {con = C352, n} => n + 352
  | {con = C353, n} => n + 353
  | {con = C354, n} => n + 354
  | {con = C355, n} => n + 355
  | {con = C356, n} => n + 356
  | {con = C357, n} => n + 357
  | {con = C358, n} => n + 358
  | {con = C359, n} => n + 359
  | {con = C360, n} => n + 360
  | {con = C361, n} => n + 361
  | {con = C362, n} => n + 362
  | {con = C363, n} => n + 363
  | {con = C364, n} => n + 364
  | {con = C365, n} => n + 365
  | {con = C366, n} => n + 366
  | {con = C367, n} => n + 367
  | {con = C368, n} => n + 368
  | {con = C369, n} => n + 369
  | {con = C370, n} => n + 370
  | {con = C371, n} => n + 371
  | {con = C372, n} => n + 372
  | {con = C373, n} => n + 373
  | {con = C374, n} => n + 374
  | {con = C375, n} => n + 375
  | {con = C376, n} => n + 376
  | {con = C377, n} => n + 377
  | {con = C378, n} => n + 378
  | {con = C379, n} => n + 379
  | {con = C380, n} => n + 380
  | {con = C381, n} => n + 381
  | {con = C382, n} => n + 382
  | {con = C383, n} => n + 383
  | {con = C384, n} => n + 384
  | {con = C385, n} => n + 385
  | {con = C386, n} => n + 386
  | {con = C387, n} => n + 387
  | {con = C388, n} => n + 388
  | {con = C389, n} => n + 389
  | {con = C390, n} => n + 390
  | {con = C391, n} => n + 391
  | {con = C392, n} => n + 392
  | {con = C393, n} => n + 393
  | {con = C394, n} => n + 394
  | {con = C395, n} => n + 395
  | {con = C396, n} => n + 396
  | {con = C397, n} => n + 397
  | {con = C398, n} => n + 398
  | {con = C399, n} => n + 399
  | {con = C400, n} => n + 400
  | {con = C401, n} => n + 401
  | {con = C402, n} => n + 402
  | {con = C403, n} => n + 403
  | {con = C404, n} => n + 404
  | {con = C405, n} => n + 405
  | {con = C406, n} => n + 406
  | {con = C407, n} => n + 407
  | {con = C408, n} => n + 408
  | {con = C409, n} => n + 409
  | {con = C410, n} => n + 410
  | {con = C411, n} => n + 411
  | {con = C412, n} => n + 412
  | {con = C413, n} => n + 413
  | {con = C414, n} => n + 414
  | {con = C415, n} => n + 415
  | {con = C416, n} => n + 416
  | {con = C417, n} => n + 417
  | {con = C418, n} => n + 418
  | {con = C419, n} => n + 419
  | {con = C420, n} => n + 420
  | {con = C421, n} => n + 421
  | {con = C422, n} => n + 422
  | {con = C423, n} => n + 423
  | {con = C424, n} => n + 424
  | {con = C425, n} => n + 425
  | {con = C426, n} => n + 426
  | {con = C427, n} => n + 427
  | {con = C428, n} => n + 428
  | {con = C429, n} => n + 429
  | {con = C430, n} => n + 430
  | {con = C431, n} => n + 431
  | {con = C432, n} => n + 432
  | {con = C433, n} => n + 433
  | {con = C434, n} => n + 434
  | {con = C435, n} => n + 435
  | {con = C436, n} => n + 436
  | {con = C437, n} => n + 437
  | {con = C438, n} => n + 438
  | {con = C439, n} => n + 439
  | {con = C440, n} => n + 440
  | {con = C441, n} => n + 441
  | {con = C442, n} => n + 442
  | {con = C443, n} => n + 443
  | {con = C444, n} => n + 444
  | {con = C445, n} => n + 445
  | {con = C446, n} => n + 446
  | {con = C447, n} => n + 447
  | {con = C448, n} => n + 448
  | {con = C449, n} => n + 449
  | {con = C450, n} => n + 450
  | {con = C451, n} => n + 451
  | {con = C452, n} => n + 452
  | {con = C453, n} => n + 453
  | {con = C454, n} => n + 454
  | {con = C455, n} => n + 455
  | {con = C456, n} => n + 456
  | {con = C457, n} => n + 457
  | {con = C458, n} => n + 458
  | {con = C459, n} => n + 459
  | {con = C460, n} => n + 460
  | {con = C461, n} => n + 461
  | {con = C462, n} => n + 462
  | {con = C463, n} => n + 463
  | {con = C464, n} => n + 464
  | {con = C465, n} => n + 465
  | {con = C466, n} => n + 466
  | {con = C467, n} => n + 467
  | {con = C468, n} => n + 468
  | {con = C469, n} => n + 469
  | {con = C470, n} => n + 470
  | {con = C471, n} => n + 471
  | {con = C472, n} => n + 472
  | {con = C473, n} => n + 473
  | {con = C474, n} => n + 474
  | {con = C475, n} => n + 475
  | {con = C476, n} => n + 476
  | {con = C477, n} => n + 477
  | {con = C478, n} => n + 478
  | {con = C479, n} => n + 479
  | {con = C480, n} => n + 480
  | {con = C481, n} => n + 481
  | {con = C482, n} => n + 482
  | {con = C483, n} => n + 483
  | {con = C484, n} => n + 484
  | {con = C485, n} => n + 485
  | {con = C486, n} => n + 486
  | {con = C487, n} => n + 487
  | {con = C488, n} => n + 488
  | {con = C489, n} => n + 489
  | {con = C490, n} => n + 490
  | {con = C491, n} => n + 491
  | {con = C492, n} => n + 492
  | {con = C493, n} => n + 493
  | {con = C494, n} => n + 494
  | {con = C495, n} => n + 495
  | {con = C496, n} => n + 496
  | {con = C497, n} => n + 497
  | {con = C498, n} => n + 498
  | {con = C499, n} => n + 499
  | {con = C500, n} => n + 500
  | {con = C501, n} => n + 501
  | {con = C502, n} => n + 502
  | {con = C503, n} => n + 503
  | {con = C504, n} => n + 504
  | {con = C505, n} => n + 505
  | {con = C506, n} => n + 506
  | {con = C507, n} => n + 507
  | {con = C508, n} => n + 508
  | {con = C509, n} => n + 509
  | {con = C510, n} => n + 510
  | {con = C511, n} => n + 511
  | {con = C512, n} => n + 512
  | {con = C513, n} => n + 513
  | {con = C514, n} => n + 514
  | {con = C515, n} => n + 515
  | {con = C516, n} => n + 516
  | {con = C517, n} => n + 517
  | {con = C518, n} => n + 518
  | {con = C519, n} => n + 519
  | {con = C520, n} => n + 520
  | {con = C521, n} => n + 521
  | {con = C522, n} => n + 522
  | {con = C523, n} => n + 523
  | {con = C524, n} => n + 524
  | {con = C525, n} => n + 525
  | {con = C526, n} => n + 526
  | {con = C527, n} => n + 527
  | {con = C528, n} => n + 528
  | {con = C529, n} => n + 529
  | {con = C530, n} => n + 530
  | {con = C531, n} => n + 531
  | {con = C532, n} => n + 532
  | {con = C533, n} => n + 533
  | {con = C534, n} => n + 534
  | {con = C535, n} => n + 535
  | {con = C536, n} => n + 536
  | {con = C537, n} => n + 537
  | {con = C538, n} => n + 538
  | {con = C539, n} => n + 539
  | {con = C540, n} => n + 540
  | {con = C541, n} => n + 541
  | {con = C542, n} => n + 542
  | {con = C543, n} => n + 543
  | {con = C544, n} => n + 544
  | {con = C545, n} => n + 545
  | {con = C546, n} => n + 546
  | {con = C547, n} => n + 547
  | {con = C548, n} => n + 548
  | {con = C549, n} => n + 549
  | {con = C550, n} => n + 550
  | {con = C551, n} => n + 551
  | {con = C552, n} => n + 552
  | {con = C553, n} => n + 553
  | {con = C554, n} => n + 554
  | {con = C555, n} => n + 555
  | {con = C556, n} => n + 556
  | {con = C557, n} => n + 557
  | {con = C558, n} => n + 558
  | {con = C559, n} => n + 559
  | {con = C560, n} => n + 560
  | {con = C561, n} => n + 561
  | {con = C562, n} => n + 562
  | {con = C563, n} => n + 563
  | {con = C564, n} => n + 564
  | {con = C565, n} => n + 565
  | {con = C566, n} => n + 566
  | {con = C567, n} => n + 567
  | {con = C568, n} => n + 568
  | {con = C569, n} => n + 569
  | {con = C570, n} => n + 570
  | {con = C571, n} => n + 571
  | {con = C572, n} => n + 572
  | {con = C573, n} => n + 573
  | {con = C574, n} => n + 574
  | {con = C575, n} => n + 575
  | {con = C576, n} => n + 576
  | {con = C577, n} => n + 577
  | {con = C578, n} => n + 578
  | {con = C579, n} => n + 579
  | {con = C580, n} => n + 580
  | {con = C581, n} => n + 581
  | {con = C582, n} => n + 582
  | {con = C583, n} => n + 583
  | {con = C584, n} => n + 584
  | {con = C585, n} => n + 585
  | {con = C586, n} => n + 586
  | {con = C587, n} => n + 587
  | {con = C588, n} => n + 588
  | {con = C589, n} => n + 589
  | {con = C590, n} => n + 590
  | {con = C591, n} => n + 591
  | {con = C592, n} => n + 592
  | {con = C593, n} => n + 593
  | {con = C594, n} => n + 594
  | {con = C595, n} => n + 595
  | {con = C596, n} => n + 596
  | {con = C597, n} => n + 597
  | {con = C598, n} => n + 598
  | {con = C599, n} => n + 599
  | {con = C600, n} => n + 600
  | {con = C601, n} => n + 601
  | {con = C602, n} => n + 602
  | {con = C603, n} => n + 603
  | {con = C604, n} => n + 604
  | {con = C605, n} => n + 605
  | {con = C606, n} => n + 606
  | {con = C607, n} => n + 607
  | {con = C608, n} => n + 608
  | {con = C609, n} => n + 609
  | {con = C610, n} => n + 610
  | {con = C611, n} => n + 611
  | {con = C612, n} => n + 612
  | {con = C613, n} => n + 613
  | {con = C614, n} => n + 614
  | {con = C615, n} => n + 615
  | {con = C616, n} => n + 616
  | {con = C617, n} => n + 617
  | {con = C618, n} => n + 618
  | {con = C619, n} => n + 619
  | {con = C620, n} => n + 620
  | {con = C621, n} => n + 621
  | {con = C622, n} => n + 622
  | {con = C623, n} => n + 623
  | {con = C624, n} => n + 624
  | {con = C625, n} => n + 625
  | {con = C626, n} => n + 626
  | {con = C627, n} => n + 627
  | {con = C628, n} => n + 628
  | {con = C629, n} => n + 629
  | {con = C630, n} => n + 630
  | {con = C631, n} => n + 631
  | {con = C632, n} => n + 632
  | {con = C633, n} => n + 633
  | {con = C634, n} => n + 634
  | {con = C635, n} => n + 635
  | {con = C636, n} => n + 636
  | {con = C637, n} => n + 637
  | {con = C638, n} => n + 638
  | {con = C639, n} => n + 639
  | {con = C640, n} => n + 640
  | {con = C641, n} => n + 641
  | {con = C642, n} => n + 642
  | {con = C643, n} => n + 643
  | {con = C644, n} => n + 644
  | {con = C645, n} => n + 645
  | {con = C646, n} => n + 646
  | {con = C647, n} => n + 647
  | {con = C648, n} => n + 648
  | {con = C649, n} => n + 649
  | {con = C650, n} => n + 650
  | {con = C651, n} => n + 651
  | {con = C652, n} => n + 652
  | {con = C653, n} => n + 653
  | {con = C654, n} => n + 654
  | {con = C655, n} => n + 655
  | {con = C656, n} => n + 656
  | {con = C657, n} => n + 657
  | {con = C658, n} => n + 658
  | {con = C659, n} => n + 659
  | {con = C660, n} => n + 660
  | {con = C661, n} => n + 661
  | {con = C662, n} => n + 662
  | {con = C663, n} => n + 663
  | {con = C664, n} => n + 664
  | {con = C665, n} => n + 665
  | {con = C666, n} => n + 666
  | {con = C667, n} => n + 667
  | {con = C668, n} => n + 668
  | {con = C669, n} => n + 669
  | {con = C670, n} => n + 670
  | {con = C671, n} => n + 671
  | {con = C672, n} => n + 672
  | {con = C673, n} => n + 673
  | {con = C674, n} => n + 674
  | {con = C675, n} => n + 675
  | {con = C676, n} => n + 676
  | {con = C677, n} => n + 677
  | {con = C678, n} => n + 678
  | {con = C679, n} => n + 679
  | {con = C680, n} => n + 680
  | {con = C681, n} => n + 681
  | {con = C682, n} => n + 682
  | {con = C683, n} => n + 683
  | {con = C684, n} => n + 684
  | {con = C685, n} => n + 685
  | {con = C686, n} => n + 686
  | {con = C687, n} => n + 687
  | {con = C688, n} => n + 688
  | {con = C689, n} => n + 689
  | {con = C690, n} => n + 690
  | {con = C691, n} => n + 691
  | {con = C692, n} => n + 692
  | {con = C693, n} => n + 693
  | {con = C694, n} => n + 694
  | {con = C695, n} => n + 695
  | {con = C696, n} => n + 696
  | {con = C697, n} => n + 697
  | {con = C698, n} => n + 698
  | {con = C699, n} => n + 699
  | {con = C700, n} => n + 700
  | {con = C701, n} => n + 701
  | {con = C702, n} => n + 702
  | {con = C703, n} => n + 703
  | {con = C704, n} => n + 704
  | {con = C705, n} => n + 705
  | {con = C706, n} => n + 706
  | {con = C707, n} => n + 707
  | {con = C708, n} => n + 708
  | {con = C709, n} => n + 709
  | {con = C710, n} => n + 710
  | {con = C711, n} => n + 711
  | {con = C712, n} => n + 712
  | {con = C713, n} => n + 713
  | {con = C714, n} => n + 714
  | {con = C715, n} => n + 715
  | {con = C716, n} => n + 716
  | {con = C717, n} => n + 717
  | {con = C718, n} => n + 718
  | {con = C719, n} => n + 719
  | {con = C720, n} => n + 720
  | {con = C721, n} => n + 721
  | {con = C722, n} => n + 722
  | {con = C723, n} => n + 723
  | {con = C724, n} => n + 724
  | {con = C725, n} => n + 725
  | {con = C726, n} => n + 726
  | {con = C727, n} => n + 727
  | {con = C728, n} => n + 728
  | {con = C729, n} => n + 729
  | {con = C730, n} => n + 730
  | {con = C731, n} => n + 731
  | {con = C732, n} => n + 732
  | {con = C733, n} => n + 733
  | {con = C734, n} => n + 734
  | {con = C735, n} => n + 735
  | {con = C736, n} => n + 736
  | {con = C737, n} => n + 737
  | {con = C738, n} => n + 738
  | {con = C739, n} => n + 739
  | {con = C740, n} => n + 740
  | {con = C741, n} => n + 741
  | {con = C742, n} => n + 742
  | {con = C743, n} => n + 743
  | {con = C744, n} => n + 744
  | {con = C745, n} => n + 745
  | {con = C746, n} => n + 746
  | {con = C747, n} => n + 747
  | {con = C748, n} => n + 748
  | {con = C749, n} => n + 749
  | {con = C750, n} => n + 750
  | {con = C751, n} => n + 751
  | {con = C752, n} => n + 752
  | {con = C753, n} => n + 753
  | {con = C754, n} => n + 754
  | {con = C755, n} => n + 755
  | {con = C756, n} => n + 756
  | {con = C757, n} => n + 757
  | {con = C758, n} => n + 758
  | {con = C759, n} => n + 759
  | {con = C760, n} => n + 760
  | {con = C761, n} => n + 761
  | {con = C762, n} => n + 762
  | {con = C763, n} => n + 763
  | {con = C764, n} => n + 764
  | {con = C765, n} => n + 765
  | {con = C766, n} => n + 766
  | {con = C767, n} => n + 767
  | {con = C768, n} => n + 768
  | {con = C769, n} => n + 769
  | {con = C770, n} => n + 770
  | {con = C771, n} => n + 771
  | {con = C772, n} => n + 772
  | {con = C773, n} => n + 773
  | {con = C774, n} => n + 774
  | {con = C775, n} => n + 775
  | {con = C776, n} => n + 776
  | {con = C777, n} => n + 777
  | {con = C778, n} => n + 778
  | {con = C779, n} => n + 779
  | {con = C780, n} => n + 780
  | {con = C781, n} => n + 781
  | {con = C782, n} => n + 782
  | {con = C783, n} => n + 783
  | {con = C784, n} => n + 784
  | {con = C785, n} => n + 785
  | {con = C786, n} => n + 786
  | {con = C787, n} => n + 787
  | {con = C788, n} => n + 788
  | {con = C789, n} => n + 789
  | {con = C790, n} => n + 790
  | {con = C791, n} => n + 791
  | {con = C792, n} => n + 792
  | {con = C793, n} => n + 793
  | {con = C794, n} => n + 794
  | {con = C795, n} => n + 795
  | {con = C796, n} => n + 796
  | {con = C797, n} => n + 797
  | {con = C798, n} => n + 798
  | {con = C799, n} => n + 799
  | {con = C800, n} => n + 800
  | {con = C801, n} => n + 801
  | {con = C802, n} => n + 802
  | {con = C803, n} => n + 803
  | {con = C804, n} => n + 804
  | {con = C805, n} => n + 805
  | {con = C806, n} => n + 806
  | {con = C807, n} => n + 807
  | {con = C808, n} => n + 808
  | {con = C809, n} => n + 809
  | {con = C810, n} => n + 810
  | {con = C811, n} => n + 811
  | {con = C812, n} => n + 812
  | {con = C813, n} => n + 813
  | {con = C814, n} => n + 814
  | {con = C815, n} => n + 815
  | {con = C816, n} => n + 816
  | {con = C817, n} => n + 817
  | {con = C818, n} => n + 818
  | {con = C819, n} => n + 819
  | {con = C820, n} => n + 820
  | {con = C821, n} => n + 821
  | {con = C822, n} => n + 822
  | {con = C823, n} => n + 823
  | {con = C824, n} => n + 824
  | {con = C825, n} => n + 825
  | {con = C826, n} => n + 826
  | {con = C827, n} => n + 827
  | {con = C828, n} => n + 828
  | {con = C829, n} => n + 829
  | {con = C830, n} => n + 830
  | {con = C831, n} => n + 831
  | {con = C832, n} => n + 832
  | {con = C833, n} => n + 833
  | {con = C834, n} => n + 834
  | {con = C835, n} => n + 835
  | {con = C836, n} => n + 836
  | {con = C837, n} => n + 837
  | {con = C838, n} => n + 838
  | {con = C839, n} => n + 839
  | {con = C840, n} => n + 840
  | {con = C841, n} => n + 841
  | {con = C842, n} => n + 842
  | {con = C843, n} => n + 843
  | {con = C844, n} => n + 844
  | {con = C845, n} => n + 845
  | {con = C846, n} => n + 846
  | {con = C847, n} => n + 847
  | {con = C848, n} => n + 848
  | {con = C849, n} => n + 849
  | {con = C850, n} => n + 850
  | {con = C851, n} => n + 851
  | {con = C852, n} => n + 852
  | {con = C853, n} => n + 853
  | {con = C854, n} => n + 854
  | {con = C855, n} => n + 855
  | {con = C856, n} => n + 856
  | {con = C857, n} => n + 857
  | {con = C858, n} => n + 858
  | {con = C859, n} => n + 859
  | {con = C860, n} => n + 860
  | {con = C861, n} => n + 861
  | {con = C862, n} => n + 862
  | {con = C863, n} => n + 863
  | {con = C864, n} => n + 864
  | {con = C865, n} => n + 865
  | {con = C866, n} => n + 866
  | {con = C867, n} => n + 867
  | {con = C868, n} => n + 868
  | {con = C869, n} => n + 869
  | {con = C870, n} => n + 870
  | {con = C871, n} => n + 871
  | {con = C872, n} => n + 872
  | {con = C873, n} => n + 873
  | {con = C874, n} => n + 874
  | {con = C875, n} => n + 875
  | {con = C876, n} => n + 876
  | {con = C877, n} => n + 877
  | {con = C878, n} => n + 878
  | {con = C879, n} => n + 879
  | {con = C880, n} => n + 880
  | {con = C881, n} => n + 881
  | {con = C882, n} => n + 882
  | {con = C883, n} => n + 883
  | {con = C884, n} => n + 884
  | {con = C885, n} => n + 885
  | {con = C886, n} => n + 886
  | {con = C887, n} => n + 887
  | {con = C888, n} => n + 888
  | {con = C889, n} => n + 889
  | {con = C890, n} => n + 890
  | {con = C891, n} => n + 891
  | {con = C892, n} => n + 892
  | {con = C893, n} => n + 893
  | {con = C894, n} => n + 894
  | {con = C895, n} => n + 895
  | {con = C896, n} => n + 896
  | {con = C897, n} => n + 897
  | {con = C898, n} => n + 898
  | {con = C899, n} => n + 899
  | {con = C900, n} => n + 900
  | {con = C901, n} => n + 901
  | {con = C902, n} => n + 902
  | {con = C903, n} => n + 903
  | {con = C904, n} => n + 904
  | {con = C905, n} => n + 905
  | {con = C906, n} => n + 906
  | {con = C907, n} => n + 907
  | {con = C908, n} => n + 908
  | {con = C909, n} => n + 909
  | {con = C910, n} => n + 910
  | {con = C911, n} => n + 911
  | {con = C912, n} => n + 912
  | {con = C913, n} => n + 913
  | {con = C914, n} => n + 914
  | {con = C915, n} => n + 915
  | {con = C916, n} => n + 916
  | {con = C917, n} => n + 917
  | {con = C918, n} => n + 918
  | {con = C919, n} => n + 919
  | {con = C920, n} => n + 920
  | {con = C921, n} => n + 921
  | {con = C922, n} => n + 922
  | {con = C923, n} => n + 923
  | {con = C924, n} => n + 924
  | {con = C925, n} => n + 925
  | {con = C926, n} => n + 926
  | {con = C927, n} => n + 927
  | {con = C928, n} => n + 928
  | {con = C929, n} => n + 929
  | {con = C930, n} => n + 930
  | {con = C931, n} => n + 931
  | {con = C932, n} => n + 932
  | {con = C933, n} => n + 933
  | {con = C934, n} => n + 934
  | {con = C935, n} => n + 935
  | {con = C936, n} => n + 936
  | {con = C937, n} => n + 937
  | {con = C938, n} => n + 938
  | {con = C939, n} => n + 939
  | {con = C940, n} => n + 940
  | {con = C941, n} => n + 941
  | {con = C942, n} => n + 942
  | {con = C943, n} => n + 943
  | {con = C944, n} => n + 944
  | {con = C945, n} => n + 945
  | {con = C946, n} => n + 946
  | {con = C947, n} => n + 947
  | {con = C948, n} => n + 948
  | {con = C949, n} => n + 949
  | {con = C950, n} => n + 950
  | {con = C951, n} => n + 951
  | {con = C952, n} => n + 952
  | {con = C953, n} => n + 953
  | {con = C954, n} => n + 954
  | {con = C955, n} => n + 955
  | {con = C956, n} => n + 956
  | {con = C957, n} => n + 957
  | {con = C958, n} => n + 958
  | {con = C959, n} => n + 959
  | {con = C960, n} => n + 960
  | {con = C961, n} => n + 961
  | {con = C962, n} => n + 962
  | {con = C963, n} => n + 963
  | {con = C964, n} => n + 964
  | {con = C965, n} => n + 965
  | {con = C966, n} => n + 966
  | {con = C967, n} => n + 967
  | {con = C968, n} => n + 968
  | {con = C969, n} => n + 969
  | {con = C970, n} => n + 970
  | {con = C971, n} => n + 971
  | {con = C972, n} => n + 972
  | {con = C973, n} => n + 973
  | {con = C974, n} => n + 974
  | {con = C975, n} => n + 975
  | {con = C976, n} => n + 976
  | {con = C977, n} => n + 977
  | {con = C978, n} => n + 978
  | {con = C979, n} => n + 979
  | {con = C980, n} => n + 980
  | {con = C981, n} => n + 981
  | {con = C982, n} => n + 982
  | {con = C983, n} => n + 983
  | {con = C984, n} => n + 984
  | {con = C985, n} => n + 985
  | {con = C986, n} => n + 986
  | {con = C987, n} => n + 987
  | {con = C988, n} => n + 988
  | {con = C989, n} => n + 989
  | {con = C990, n} => n + 990
  | {con = C991, n} => n + 991
  | {con = C992, n} => n + 992
  | {con = C993, n} => n + 993
  | {con = C994, n} => n + 994
  | {con = C995, n} => n + 995
  | {con = C996, n} => n + 996
  | {con = C997, n} => n + 997
  | {con = C998, n} => n + 998
  | {con = C999, n} => n + 999
val () = print (Int.toString (pick (C999, 1)) ^ " " ^ Int.toString (pick (C0, 2)) ^ " "
                ^ Int.toString (index {con = C500, n = 3}) ^ "\n")
