// Estrategia de jogada:
// Como as remocoes sao limitadas ao conjunto possibleNumber, cada altura de torre S
// recebe um valor de Grundy g(S) calculado via mex (menor inteiro >= 0 ausente nos
// estados alcancaveis S - P). No turno, o agente calcula o XOR (Nim-sum) desses valores
// e busca uma remocao que zere o XOR para o adversario, priorizando os maiores valores
// permitidos. Quando todas as torres restantes tem g(S) <= 1, a logica inverte para a
// regra Misere (forca uma quantidade impar de torres com g(S) = 1 para que o oponente
// pegue a ultima pedra). Se nenhuma remocao vencer, o agente testa adicionar pedras
// com -1 na reta final (limitado a 2 usos para nao gerar loop) e usa fallbacks seguros
// para evitar qualquer jogada invalida.

/* Initial beliefs and rules */

jogada_valida(T, K) :-
    tower(T, S) & S > 0 &
    possibleNumber(K) & K <= S.

xor(0, 0, 0).
xor(A, 0, A) :- A > 0.
xor(0, B, B) :- B > 0.
xor(A, B, R) :-
    A > 0 & B > 0 &
    BitA = A mod 2 &
    BitB = B mod 2 &
    ( (BitA == BitB & BitR = 0) | (BitA \== BitB & BitR = 1) ) &
    NextA = A div 2 &
    NextB = B div 2 &
    xor(NextA, NextB, SubR) &
    R = SubR * 2 + BitR.

resumo_tabuleiro([], 0, 0, 0, 0).
resumo_tabuleiro([tower(_, S) | Rest], TotalXor, Gt1, Eq1, Active) :-
    grundy(S, G) &
    resumo_tabuleiro(Rest, SubXor, SubGt1, SubEq1, SubAct) &
    xor(G, SubXor, TotalXor) &
    ( (S > 0 & Active = SubAct + 1) | (S == 0 & Active = SubAct) ) &
    ( (G > 1 & Gt1 = SubGt1 + 1 & Eq1 = SubEq1)
    | (G == 1 & Gt1 = SubGt1 & Eq1 = SubEq1 + 1)
    | (G == 0 & Gt1 = SubGt1 & Eq1 = SubEq1) ).

jogada_vencedora_o1(TotalXor, Gt1, Eq1, OldG, NewG) :-
    xor(TotalXor, OldG, TempXor) &
    xor(TempXor, NewG, NewXor) &
    ( (OldG > 1 & D_Gt1_1 = -1) | (OldG <= 1 & D_Gt1_1 = 0) ) &
    ( (NewG > 1 & D_Gt1_2 = 1)  | (NewG <= 1 & D_Gt1_2 = 0) ) &
    NewGt1 = Gt1 + D_Gt1_1 + D_Gt1_2 &
    ( (OldG == 1 & D_Eq1_1 = -1) | (OldG \== 1 & D_Eq1_1 = 0) ) &
    ( (NewG == 1 & D_Eq1_2 = 1)  | (NewG \== 1 & D_Eq1_2 = 0) ) &
    NewEq1 = Eq1 + D_Eq1_1 + D_Eq1_2 &
    ( (NewGt1 > 0 & NewXor == 0)
    | (NewGt1 == 0 & (NewEq1 mod 2) == 1) ).

/* Initial goals */

!start.

/* Plans */

+!start : true <-
    .print("Agente maria costa iniciado.").

+start : .my_name(Me) & .term2string(Me, MeStr) & player(MeStr) <-
    .abolish(grundy(_, _));
    .abolish(last_removed(_));
    .abolish(add_used(_));
    .abolish(max_g_calc(_));
    +last_removed(0);
    +add_used(0);
    +grundy(0, 0);
    +max_g_calc(0);
    .findall(S, tower(_, S), Sizes);
    if (Sizes \== []) {
        .max(Sizes, MaxS);
        Limite = MaxS + 100;
        !garantir_grundy(Limite);
    }.

+!garantir_grundy(TargetS) : max_g_calc(CurMax) & TargetS <= CurMax <- true.
+!garantir_grundy(TargetS) : max_g_calc(CurMax) & TargetS > CurMax <-
    Start = CurMax + 1;
    !calcular_grundy_ate(Start, TargetS).

+!calcular_grundy_ate(Curr, Max) : Curr > Max <-
    -max_g_calc(_);
    +max_g_calc(Max).

+!calcular_grundy_ate(Curr, Max) : Curr <= Max <-
    .findall(GNext, (possibleNumber(P) & P <= Curr & Prev = Curr - P & grundy(Prev, GNext)), ReachableG);
    !encontrar_mex(0, ReachableG, Mex);
    +grundy(Curr, Mex);
    Next = Curr + 1;
    !calcular_grundy_ate(Next, Max).

+!encontrar_mex(Candidate, List, Candidate) : not .member(Candidate, List) <- true.
+!encontrar_mex(Candidate, List, Mex) : .member(Candidate, List) <-
    NextCand = Candidate + 1;
    !encontrar_mex(NextCand, List, Mex).

/* Turno do Agente */

+round(N, WhoPlays) : .my_name(Me) & .term2string(Me, WhoPlays) <-
    .findall(tower(T, S), tower(T, S), AllTowers);
    .findall(S, .member(tower(_, S), AllTowers), Sizes);
    if (Sizes \== []) {
        .max(Sizes, MaxS);
        Need = MaxS + 60;
        !garantir_grundy(Need);
    };
    .findall(P, possibleNumber(P), RawNums);
    .sort(RawNums, AscNums);
    .reverse(AscNums, DescNums);
    ?resumo_tabuleiro(AllTowers, TotalXor, Gt1, Eq1, Active);
    !escolher_melhor_jogada(AllTowers, DescNums, TotalXor, Gt1, Eq1, Active, BestT, BestK);
    !executar_jogada(BestT, BestK).

+round(_, WhoPlays) : .my_name(Me) & .term2string(Me, MeStr) & MeStr \== WhoPlays.

// Remocao vencedora pelo Teorema de Grundy + Misere Nim
+!escolher_melhor_jogada(Towers, DescNums, TotalXor, Gt1, Eq1, _, BestT, BestK) :
    .member(K, DescNums) &
    .member(tower(T, S), Towers) & S >= K &
    grundy(S, OldG) &
    NewS = S - K &
    grundy(NewS, NewG) &
    jogada_vencedora_o1(TotalXor, Gt1, Eq1, OldG, NewG)
<-
    BestT = T;
    BestK = K.

// Uso tatico de -1 (adicionar floor(LastK / 2)) na reta final
+!escolher_melhor_jogada(Towers, _, TotalXor, Gt1, Eq1, Active, BestT, -1) :
    Active <= 15 &
    add_used(Used) & Used < 2 &
    last_removed(LastK) & LastK > 1 &
    Add = LastK div 2 & Add > 0 &
    .member(tower(T, S), Towers) &
    grundy(S, OldG) &
    NewS = S + Add &
    grundy(NewS, NewG) &
    jogada_vencedora_o1(TotalXor, Gt1, Eq1, OldG, NewG)
<-
    -add_used(_);
    NewUsed = Used + 1;
    +add_used(NewUsed);
    BestT = T.

// Fallback inteligente: maior remocao legal sem zerar a ultima pedra
+!escolher_melhor_jogada(Towers, DescNums, _, _, _, _, BestT, BestK) :
    .member(K, DescNums) &
    .member(tower(T, S), Towers) & S >= K &
    NewS = S - K &
    (NewS > 0 | (.member(tower(OtherT, OtherS), Towers) & OtherT \== T & OtherS > 0))
<-
    BestT = T;
    BestK = K.

// Fallback final garantido
+!escolher_melhor_jogada(_, _, _, _, _, _, BestT, BestK) :
    jogada_valida(T, K)
<-
    BestT = T;
    BestK = K.

+!executar_jogada(T, K) <-
    -last_removed(_);
    if (K > 0) {
        +last_removed(K);
    } else {
        +last_removed(0);
    };
    play(T, K).

{ include("$jacamo/templates/common-cartago.asl") }
{ include("$jacamo/templates/common-moise.asl") }