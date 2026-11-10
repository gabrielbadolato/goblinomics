-- Janela do Goblinomics (GoblinomicsJanela): Resumo, Leilão, Ofertas, NPC, Profissões, Guia, Caixas e Coleta, com os dados do Dados.lua.
-- Abre pela moeda do minimapa. Fica num arquivo à parte: se algo aqui falhar, a dica do item continua.

local _, G = ...
if not G or not G.D then return end
local D = G.D
local dizer, moeda, numero = G.dizer, G.moeda, G.numero
local OURO, CINZA, VERDE, BRANCO = "|cffffd100", "|cff9d9d9d", "|cff40ff40", "|cffffffff"
local LINHAS, ALTURA = 15, 22
local TAXA = 0.05

local janela, abaAtual, linhasDaAba, deslocamento, selecionada = nil, "resumo", {}, 0, nil
-- Todas as linhas da aba, antes do filtro por nome; o texto do filtro; o cabeçalho inteiro (o da tela pode vir encurtado).
local linhasCruas, filtroAtual, cabecalhoInteiro = {}, "", ""
-- Ordenação por coluna: clicar no título de uma coluna ordena por ela; de novo, inverte; a terceira vez volta à
-- ordem da aba. Cada aba guarda a sua escolha. As linhas trazem em k = {v1, v2, v3} o valor de cada coluna;
-- sem k, vale o texto. Com seções, a ordem é dentro de cada uma.
local ordemDasAbas, podeOrdenar = {}, false

local function valorDaColuna(linha, coluna)
  if linha.k and linha.k[coluna] ~= nil then return linha.k[coluna] end
  local textoDaColuna = (coluna == 1 and linha.esq) or (coluna == 2 and linha.meio) or linha.dir
  return string.lower((string.gsub(string.gsub(string.gsub(textoDaColuna or "", "|c%x%x%x%x%x%x%x%x", ""), "|r", ""), "|T.-|t", "")))
end

local function ordenar(linhas)
  local o = podeOrdenar and ordemDasAbas[abaAtual]
  if not o then return linhas end
  local function antes(a, b)
    local va, vb = valorDaColuna(a, o.coluna), valorDaColuna(b, o.coluna)
    if type(va) ~= type(vb) then return type(va) == "number" end   -- números antes de textos
    if va == vb then return false end
    if o.sentido == 1 then return va < vb end
    return va > vb
  end
  local saida, grupo = {}, {}
  local function despejar()
    table.sort(grupo, antes)
    for _, l in ipairs(grupo) do saida[#saida + 1] = l end
    grupo = {}
  end
  for _, l in ipairs(linhas) do
    if l.titulo then despejar(); saida[#saida + 1] = l else grupo[#grupo + 1] = l end
  end
  despejar()
  return saida
end

-- A informação-chave da aba (profissão escolhida, total, saldo, filtro ligado): vai numa linha própria, maior e em cor,
-- acima da explicação. As abas a devolvem antes de uma quebra de linha: "destaque\nexplicação".
local destaqueAtual = ""
local function B(texto) return "|cffffffff" .. tostring(texto) .. "|r" end
-- Na linha de destaque o espaço é curto: de 1 ouro para cima, o valor vai arredondado para ouro inteiro.
local function redonda(cobre)
  if math.abs(cobre) >= 10000 then return moeda(math.floor(cobre / 10000 + 0.5) * 10000) end
  return moeda(cobre)
end

-- Os avisos vão para o chat e também para a linha de estado da janela, onde ficam à vista por alguns segundos.
local dizerNoChat = dizer
local avisoNaJanela, avisoAte = nil, 0
local function relogio() return (GetTime and GetTime()) or 0 end
dizer = function(texto, curto)
  dizerNoChat(texto)
  -- a linha de estado é estreita: avisos longos trazem uma versão curta para ela
  avisoNaJanela, avisoAte = curto or texto, relogio() + 10
  if janela and janela.estado and janela:IsShown() then janela.estado:SetText(OURO .. avisoNaJanela .. "|r") end
end

local function textoDoEstado()
  if avisoNaJanela and relogio() <= avisoAte then return OURO .. avisoNaJanela .. "|r" end
  avisoNaJanela = nil
  local velhos = G.diasDosDados and G.diasDosDados()
  if velhos then return "|cffff5050Preços de " .. velhos .. (velhos == 1 and " dia" or " dias") .. " atrás: a atualização parou|r" end
  -- No título cabe pouco: "9202 itens · Horde 114 · há 51 min".
  local curto = string.gsub(G.resumo(), " Auction House", "")
  curto = string.gsub(curto, " itens de ", " itens  ·  ")
  curto = string.gsub(curto, ", coletados ", "  ·  ")
  return curto
end

-- O cabeçalho tem duas linhas. Texto maior que isso é cortado no fim de uma frase, e o resto aparece ao passar o mouse.
local LIMITE_DO_CABECALHO = 190
local MAIS = "(passe o mouse)"
-- O tamanho que o texto ocupa na tela: sem os códigos de cor, e com cada ícone (as moedas) valendo duas letras.
local function tamanhoNaTela(texto)
  local limpo = string.gsub(texto, "|T.-|t", "xx")
  limpo = string.gsub(limpo, "|c%x%x%x%x%x%x%x%x", "")
  limpo = string.gsub(limpo, "|r", "")
  -- letras, e não bytes: em UTF-8 cada acento e cada "·" ocupam dois ou três bytes
  return #(string.gsub(limpo, "[\128-\191]", ""))
end

-- Corta só no fim de uma frase, para nunca partir um código de cor ou de ícone ao meio. Sem fim de frase que
-- caiba, o texto vai inteiro e a própria caixa o limita.
local function encurtar(texto, limite)
  limite = limite or LIMITE_DO_CABECALHO
  if tamanhoNaTela(texto) <= limite then return texto, false end
  local corte, de = nil, 1
  while true do
    local p = string.find(texto, ". ", de, true)
    if not p or tamanhoNaTela(string.sub(texto, 1, p)) > limite - (#MAIS + 2) then break end
    corte, de = p, p + 1
  end
  if not corte then return texto, true end
  return string.sub(texto, 1, corte) .. " " .. OURO .. MAIS .. "|r", true
end

local function semCores(texto)
  return (string.gsub(string.gsub(texto or "", "|c%x%x%x%x%x%x%x%x", ""), "|r", ""))
end

-- Filtro por nome: ficam as linhas cujo texto da esquerda contém o que foi digitado, e os títulos das seções que sobraram.
local function filtrar(linhas)
  if filtroAtual == "" then return linhas end
  local saida, titulo = {}, nil
  for _, l in ipairs(linhas) do
    if l.titulo then
      titulo = l
    elseif string.find(string.lower(semCores(l.esq)), filtroAtual, 1, true)
      or (l.busca and string.find(string.lower(l.busca), filtroAtual, 1, true)) then
      if titulo then saida[#saida + 1] = titulo; titulo = nil end
      saida[#saida + 1] = l
    end
  end
  return saida
end

-- ---- Dados ----

local function nome(id)
  return (D.nomes and D.nomes[id]) or (D.cat and D.cat[id] and D.cat[id][1]) or ("item " .. id)
end

local function meuNome()
  local eu = UnitName and UnitName("player")
  return eu or ""
end

-- ---- Favoritos ----
-- GoblinomicsOpcoes.favoritos[id] = {p = preço na visita atual, a = preço na visita anterior, t = hora da visita}.
-- Como no site: uma visita só vira "a anterior" depois de 2 horas, e só mudanças de 5% ou mais aparecem.
local VISITA, MUDANCA = 2 * 3600, 0.05
local visitaConferida = false

local function favoritos()
  if type(GoblinomicsOpcoes) ~= "table" then return {} end
  if type(GoblinomicsOpcoes.favoritos) ~= "table" then GoblinomicsOpcoes.favoritos = {} end
  return GoblinomicsOpcoes.favoritos
end

local function agora()
  return (time and time()) or 0
end

local function ehFavorito(id)
  return id ~= nil and favoritos()[id] ~= nil
end
G.ehFavorito = ehFavorito

local function alternarFavorito(id)
  local f = favoritos()
  if f[id] then
    f[id] = nil
    dizer(nome(id) .. " saiu dos favoritos.")
  else
    local i = D.itens[id]
    f[id] = {p = i and i.m or nil, t = agora()}
    dizer(nome(id) .. " entrou nos favoritos. Eles ficam no alto da aba Resumo.")
  end
end

-- Uma vez por sessão: o preço guardado há 2 horas ou mais vira o "da última visita".
local function conferirVisita()
  if visitaConferida then return end
  visitaConferida = true
  local t = agora()
  for id, f in pairs(favoritos()) do
    local i = D.itens[id]
    if type(f) == "table" and (not f.t or t - f.t >= VISITA) then
      f.a = f.p
      f.p = i and i.m or f.p
      f.t = t
    end
  end
end

-- A estrela de cada linha: acesa nos favoritos; nas outras linhas só aparece, apagada, com o mouse em cima,
-- para a lista não ficar cheia de estrelas cinzas. Clicar nela marca ou desmarca.
local ESTRELA = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
G.ESTRELA = ESTRELA

local function pintarEstrela(linha, comMouse)
  local e, d = linha.estrela, linha.dados
  if not e then return end
  if not d or not d.id then e:Hide(); return end
  if ehFavorito(d.id) then
    if e.figura.SetDesaturated then e.figura:SetDesaturated(false) end
    e:SetAlpha(1); e:Show()
  elseif comMouse then
    if e.figura.SetDesaturated then e.figura:SetDesaturated(true) end
    e:SetAlpha(0.45); e:Show()
  else
    e:Hide()
  end
end

-- `aoMudar` redesenha a lista depois do clique.
local function criarEstrela(linha, aoMudar)
  local e = CreateFrame("Button", nil, linha)
  e:SetSize(14, 14)
  e.figura = e:CreateTexture(nil, "OVERLAY")
  e.figura:SetAllPoints(e)
  e.figura:SetTexture(ESTRELA)
  e:SetScript("OnEnter", function(self)
    pintarEstrela(linha, true)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine((linha.dados and ehFavorito(linha.dados.id)) and "Tirar dos favoritos" or "Marcar como favorito")
    GameTooltip:Show()
  end)
  e:SetScript("OnLeave", function()
    GameTooltip:Hide()
    pintarEstrela(linha, (linha.IsMouseOver and linha:IsMouseOver()) and true or false)
  end)
  e:SetScript("OnClick", function()
    if linha.dados and linha.dados.id then
      alternarFavorito(linha.dados.id)
      aoMudar()
    end
  end)
  e:Hide()
  linha.estrela = e
  return e
end

-- Com o mouse saindo da linha para a própria estrela, ela continua à vista.
local function mouseNaEstrela(linha)
  local e = linha.estrela
  return (e and e.IsMouseOver and e:IsMouseOver()) and true or false
end

-- Para o teste fora do jogo simular uma sessão nova.
G.esquecerVisita = function() visitaConferida = false end

local function linhasDosFavoritos()
  conferirVisita()
  local ids = {}
  for id in pairs(favoritos()) do ids[#ids + 1] = id end
  table.sort(ids, function(a, b) return nome(a) < nome(b) end)
  local linhas = {}
  for _, id in ipairs(ids) do
    local i, f = D.itens[id] or {}, favoritos()[id]
    local meio = i.m and moeda(i.m) or (CINZA .. "nada à venda|r")
    if i.m and i.h and i.h > 0 then
      local pct = math.floor((i.m - i.h) / i.h * 100 + 0.5)
      meio = meio .. (pct <= 0 and VERDE or "|cffff6060") .. string.format(" (%+d%%)", pct) .. "|r"
    end
    local dir = CINZA .. (i.h and ("média " .. moeda(i.h) .. CINZA) or "sem média ainda") .. "|r"
    if type(f) == "table" and f.a and i.m and f.a > 0 and math.abs(i.m - f.a) / f.a >= MUDANCA then
      local pct = math.floor((i.m - f.a) / f.a * 100 + 0.5)
      dir = (pct <= 0 and VERDE or "|cffff6060") .. string.format("%+d%% desde a última visita", pct) .. "|r"
    end
    linhas[#linhas + 1] = {id = id, esq = nome(id), meio = meio, dir = dir}
  end
  return linhas
end

-- A lista "|Nome|Nome|" tem o personagem? O nome do jogo pode vir sem o sobrenome, então basta começar igual.
local function euSei(quem)
  local eu = meuNome()
  return quem ~= nil and eu ~= "" and string.find(quem, "|" .. eu, 1, true) ~= nil
end

local function iconeDe(id)
  local busca = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  if not busca then return nil end
  local ok, textura = pcall(busca, id)
  return ok and textura or nil
end

local function zonaAtual()
  local a = GetRealZoneText and GetRealZoneText() or ""
  local b = GetZoneText and GetZoneText() or ""
  return a, b
end

-- Receitas com lucro agora e com saída, da que mais rende por dia para a que menos.
local function receitas(soMinhas)
  local saida = {}
  for id, f in pairs(D.fab or {}) do
    local i = D.itens[id]
    if i and i.l and i.l > 0 and i.d and i.d >= 1 and (not soMinhas or euSei(f.q)) then
      saida[#saida + 1] = {id = id, f = f, i = i, porDia = i.l * i.d}
    end
  end
  table.sort(saida, function(a, b) return a.porDia > b.porDia end)
  return saida
end

-- Mapas para a profissão ("e" ervas, "m" minérios), do maior valor médio para o menor. O valor médio é o
-- dos materiais comuns com venda, sem a taxa do leilão, como na aba Coleta do site.
local function mapas(tipo)
  local saida = {}
  for _, z in ipairs(D.coleta or {}) do
    local ids = z[tipo]
    -- Couros e peixes trazem pesos: unidades de cada item por criatura esfolada ou por peixe fisgado. Aí o
    -- valor do mapa é o esperado por ação, e não a média simples dos materiais.
    local pesos = z[tipo .. "w"]
    if ids then
      local soma, n, itens = 0, 0, {}
      for k, id in ipairs(ids) do
        local i = D.itens[id]
        if i and i.m then
          local valor = i.m * (1 - TAXA)
          -- um anúncio só, fora do habitual, não pode puxar o mapa: com média de 7 dias, vale o menor dos dois
          if pesos and i.h and i.h < i.m then valor = i.h * (1 - TAXA) end
          local peso = pesos and tonumber(pesos[k]) or nil
          itens[#itens + 1] = {id = id, valor = valor, peso = peso, rende = peso and valor * peso or valor}
          if i.d and i.d > 0 then
            if peso then soma, n = soma + valor * peso, 1 else soma, n = soma + valor, n + 1 end
          end
        end
      end
      table.sort(itens, function(a, b) return a.rende > b.rende end)
      if #itens > 0 then
        saida[#saida + 1] = {z = z.z, nv = z.nv, itens = itens, media = n > 0 and soma / n or 0, tipo = tipo,
          comPesos = pesos and true or false, quantos = z[tipo .. "q"], forever = z[tipo .. "f"]}
      end
    end
  end
  table.sort(saida, function(a, b) return a.media > b.media end)
  return saida
end

-- ---- Auctionator: cria a lista de compras lá dentro ----

local function listaNoAuctionator(nomeDaLista, termos)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not api or not api.CreateShoppingList then
    dizer("o Auctionator não está disponível para criar a lista.")
    return
  end
  if #termos == 0 then
    dizer("nada para pôr na lista.")
    return
  end
  local buscas = {}
  for _, t in ipairs(termos) do
    local busca
    if api.ConvertToSearchString then
      local ok, texto = pcall(api.ConvertToSearchString, G.QUEM_CHAMA, {searchString = t.nome, isExact = true, quantity = t.q})
      if ok and type(texto) == "string" then busca = texto end
    end
    -- Sem a conversão do Auctionator: o nome entre aspas é busca exata.
    buscas[#buscas + 1] = busca or ('"' .. t.nome .. '"')
  end
  local ok, erro = pcall(api.CreateShoppingList, G.QUEM_CHAMA, nomeDaLista, buscas)
  if ok then
    dizer(VERDE .. "lista criada no Auctionator:|r " .. nomeDaLista .. " (" .. #buscas .. " itens). Abra o leilão, aba Shopping.")
  else
    dizer("o Auctionator recusou a lista: " .. tostring(erro))
  end
end

-- ---- Aba Leilão: a consulta da casa de leilões, com os preços da última coleta ----
-- D.cat[id] = {nome, raridade (0 a 5), nível exigido, categoria, subcategoria, encaixe (só armadura)}, só de
-- itens com anúncio.

local F = {texto = "", classe = nil, sub = nil, encaixe = nil, raridade = 0, de = nil, ate = nil, ordem = "nome", sentido = 1}
local RARIDADES = {[0] = "Raridade: todas", [2] = "Incomum ou mais", [3] = "Raro ou mais", [4] = "Épico ou mais"}
local PROXIMA_RARIDADE = {[0] = 2, [2] = 3, [3] = 4, [4] = 0}
local COR_DA_RARIDADE = {[0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00", [3] = "|cff0070dd", [4] = "|cffa335ee", [5] = "|cffff8000"}
local entradas, minusculos, rolagemCat = {}, {}, 0

local function resultados()
  local saida, busca = {}, string.lower(F.texto or "")
  for id, c in pairs(D.cat or {}) do
    local i = D.itens[id]
    local nivel = c[3] or 0
    if i and i.m and (not F.classe or c[4] == F.classe) and (not F.sub or c[5] == F.sub)
      and (not F.encaixe or c[6] == F.encaixe)
      and (c[2] or 1) >= F.raridade and (not F.de or nivel >= F.de) and (not F.ate or nivel <= F.ate) then
      local achou = busca == ""
      if not achou then
        local baixo = minusculos[id]
        if not baixo then
          baixo = string.lower(c[1])
          minusculos[id] = baixo
        end
        achou = string.find(baixo, busca, 1, true) ~= nil
      end
      if achou then
        local e = entradas[id]
        if not e then
          e = {id = id, nome = c[1], raridade = c[2] or 1, nivel = nivel}
          entradas[id] = e
        end
        e.qtd, e.preco = i.q or 0, i.m
        e.pct = (i.h and i.h > 0) and ((i.m - i.h) / i.h * 100) or nil
        saida[#saida + 1] = e
      end
    end
  end
  local chave, crescente = F.ordem, F.sentido == 1
  local semMedia = crescente and 1e9 or -1e9
  table.sort(saida, function(a, b)
    local x, y = a[chave], b[chave]
    -- Sem média para comparar: vai para o fim.
    if chave == "pct" then x, y = x or semMedia, y or semMedia end
    if x ~= y then
      if crescente then return x < y else return x > y end
    end
    if a.nome ~= b.nome then return a.nome < b.nome end
    return a.id < b.id
  end)
  return saida
end

-- A lista da esquerda: todas, cada categoria, sob a escolhida as subcategorias dela e, sob a subcategoria
-- escolhida, onde a peça se veste (cabeça, ombros...).
local function categorias()
  local lista = {{rotulo = "Todas as categorias"}}
  for _, c in ipairs(D.classes or {}) do
    lista[#lista + 1] = {rotulo = c.n, c = c.id}
    if F.classe == c.id then
      for _, s in ipairs(c.s or {}) do
        lista[#lista + 1] = {rotulo = s[2], c = c.id, s = s[1]}
        if F.sub == s[1] then
          for _, e in ipairs(s[3] or {}) do lista[#lista + 1] = {rotulo = e[2], c = c.id, s = s[1], e = e[1]} end
        end
      end
    end
  end
  return lista
end

-- Com o leilão aberto, busca na hora na aba Shopping do Auctionator; fora dele, deixa uma lista pronta.
local function buscarNoAuctionator(nomeDoItem)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if api and api.MultiSearchExact and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
    local ok = pcall(api.MultiSearchExact, G.QUEM_CHAMA, {nomeDoItem})
    if ok then return end
  end
  listaNoAuctionator("Goblinomics: busca", {{nome = nomeDoItem}})
end

-- ---- Conteúdo de cada aba: {texto do cabeçalho, linhas} ----
-- Linha: id (item), esq, meio, dir, titulo (linha de seção), dica (função que preenche a dica), dados.

local opcoes = {soMinhas = true, tipoDeColeta = "e"}

-- ---- Aba Caixas: as Waylaid Crates que a pessoa tem e o jeito mais barato de encher cada uma ----
-- D.caixas[caixa] = {n = nome, r = raridade, f = Merchant's Favor que rende, {item, quantidade, nome}, ...}:
-- qualquer um dos enchimentos serve.

local comprasDasCaixas, favorDasCaixas = {}, 0

-- Bolsas e banco. O jogo guarda o que viu no banco, então conta mesmo com ele fechado.
local function tenho(id)
  local conta = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not conta then return 0 end
  local ok, n = pcall(conta, id, true)
  return (ok and type(n) == "number") and n or 0
end

-- O scan do Auctionator vale quando é de hoje; senão, o menor preço da última coleta.
local function precoDeCompra(id)
  if G.precoDoScan then
    local preco, dias = G.precoDoScan(id)
    if preco and dias == 0 then return preco end
  end
  local i = D.itens[id]
  return i and i.m
end

-- ---- Encantamentos da guilda: receitas sem item (D.serv), com os materiais e quem sabe ----
-- Não vão ao leilão, então não há lucro: o valor é o dos materiais agora.
G.linhasDosServicos = function()
  local grupos, ordem, total = {}, {}, 0
  for _, s in ipairs(D.serv or {}) do
    if not grupos[s.c] then grupos[s.c] = {}; ordem[#ordem + 1] = s.c end
    table.insert(grupos[s.c], s)
  end
  if #ordem == 0 then
    return "Nenhum encantamento nos dados\nOs dados ainda não trazem os encantamentos da guilda. Atualize os preços.", {}
  end
  table.sort(ordem)
  local linhas = {}
  for _, c in ipairs(ordem) do
    linhas[#linhas + 1] = {titulo = c}
    table.sort(grupos[c], function(a, b) return a.n < b.n end)
    for _, s in ipairs(grupos[c]) do
      local custo, falta, partes = 0, false, {}
      for k = 1, #s.m, 2 do
        local id, q = s.m[k], s.m[k + 1]
        local preco, npc = precoDeCompra(id), D.npc and D.npc[id]
        if type(npc) == "number" and (not preco or npc < preco) then preco = npc end
        if preco then custo = custo + preco * q else falta = true end
        partes[#partes + 1] = {id = id, q = q, preco = preco}
      end
      local nomes = {}
      for n in string.gmatch(s.q or "", "[^|]+") do nomes[#nomes + 1] = n end
      local curto = (nomes[1] or "") .. (nomes[2] and (", " .. nomes[2]) or "") .. (#nomes > 2 and (" +" .. (#nomes - 2)) or "")
      total = total + 1
      linhas[#linhas + 1] = {esq = (string.gsub(s.n, "^Enchant [^%-]+ %- ", "")),
        meio = falta and (CINZA .. "sem preço|r") or moeda(custo), dir = CINZA .. curto .. "|r",
        busca = (s.q or "") .. " " .. s.n, k = {s.n, falta and -1 or custo, #nomes},
        dica = function(dica)
          dica:AddLine(s.n)
          dica:AddLine(s.p .. " · " .. s.c, 0.6, 0.6, 0.6)
          for _, p in ipairs(partes) do
            dica:AddDoubleLine(p.q .. " " .. nome(p.id), p.preco and moeda(p.preco * p.q) or "sem preço", 1, 1, 1, 1, 1, 1)
          end
          dica:AddLine("Quem da guilda sabe:", 1, 0.82, 0)
          for _, n in ipairs(nomes) do dica:AddLine(n, 1, 1, 1) end
        end}
    end
  end
  return B(total) .. (total == 1 and " encantamento que a guilda faz" or " encantamentos que a guilda faz")
    .. "\nAplicados na peça, sem preço de leilão. No filtro, um nome mostra o que a pessoa faz.", linhas
end

-- Enche as caixas uma a uma, cada qual com a opção que sai mais barata contando o que já está guardado.
local function planoDaCaixa(c, quantas)
  local estoque, usos, custo, semPreco = {}, {}, 0, 0
  for k, op in ipairs(c) do estoque[k] = tenho(op[1]) end
  for _ = 1, quantas do
    local melhor, valorDoMelhor, faltaDoMelhor
    for k, op in ipairs(c) do
      local falta = math.max(0, op[2] - estoque[k])
      local preco = precoDeCompra(op[1])
      local valor = (falta == 0) and 0 or (preco and falta * preco)
      if valor and (not valorDoMelhor or valor < valorDoMelhor) then melhor, valorDoMelhor, faltaDoMelhor = k, valor, falta end
    end
    if melhor then
      estoque[melhor] = math.max(0, estoque[melhor] - c[melhor][2])
      usos[melhor] = usos[melhor] or {caixas = 0, comprar = 0}
      usos[melhor].caixas = usos[melhor].caixas + 1
      usos[melhor].comprar = usos[melhor].comprar + faltaDoMelhor
      custo = custo + valorDoMelhor
    else
      semPreco = semPreco + 1
    end
  end
  return usos, custo, semPreco
end

local function linhasDasCaixas(todas)
  local linhas, ids = {}, {}
  comprasDasCaixas = {}
  local total, caixas, semPreco, favor = 0, 0, 0, 0
  for id in pairs(D.caixas or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local c = D.caixas[id]
    local minhas = tenho(id)
    if minhas > 0 or todas then
      -- Sem a caixa, a conta é de uma só, para comparar antes de comprar a caixa.
      local usos, custo, faltou = planoDaCaixa(c, math.max(1, minhas))
      local partes = {}
      for k, op in ipairs(c) do
        local u = usos[k]
        if u then
          local levam = u.caixas * op[2]
          partes[#partes + 1] = levam .. " " .. op[3] .. (u.comprar < levam and (CINZA .. " (tem " .. (levam - u.comprar) .. ")|r") or "")
          if minhas > 0 and u.comprar > 0 then comprasDasCaixas[#comprasDasCaixas + 1] = {nome = op[3], q = u.comprar} end
        end
      end
      if minhas > 0 then total, caixas, semPreco = total + custo, caixas + minhas, semPreco + faltou end
      -- Favor que a fileira rende: o de todas as caixas dela (ou o de uma, se a pessoa não tem nenhuma).
      local rende = (c.f or 0) * math.max(1, minhas)
      if minhas > 0 then favor = favor + rende end
      local cor = (c.r or 1) >= 2 and "|cff1eff00" or BRANCO
      local meio
      if faltou > 0 and #partes == 0 then meio = CINZA .. "sem preço|r"
      elseif custo == 0 then meio = VERDE .. "já tem tudo|r"
      else meio = moeda(custo) end
      linhas[#linhas + 1] = {id = id, minhas = minhas, k = {c.n, custo or -1, nil},
        esq = (minhas > 0 and (OURO .. minhas .. "x |r") or (CINZA .. "0x |r")) .. cor .. c.n .. "|r"
          .. (rende > 0 and (CINZA .. " · |r" .. OURO .. rende .. " Favor|r") or ""),
        meio = meio, dir = table.concat(partes, " + "),
        dica = function(dica)
          dica:AddLine("Waylaid Crate: " .. c.n)
          dica:AddLine("Qualquer um destes enche a caixa:", 0.6, 0.6, 0.6)
          for _, op in ipairs(c) do
            local preco, guardado = precoDeCompra(op[1]), tenho(op[1])
            dica:AddDoubleLine(op[2] .. " " .. op[3] .. (guardado > 0 and (" (tem " .. guardado .. ")") or ""),
              preco and moeda(preco * op[2]) or "sem preço", 1, 1, 1, 1, 1, 1)
          end
          dica:AddLine("Preço do enchimento inteiro, pelo menor anúncio.", 0.6, 0.6, 0.6, true)
          if (c.f or 0) > 0 then
            local umaCaixa = custo / math.max(1, minhas)
            dica:AddLine("Rende " .. c.f .. " Merchant's Favor por caixa" .. (c.n:find("Artisan") and " (valor dos guias, não confirmado)" or "")
              .. (umaCaixa > 0 and (": " .. moeda(math.floor(umaCaixa / c.f + 0.5)) .. " por ponto.") or "."), 1, 0.82, 0, true)
            if minhas > 1 then dica:AddLine("Suas " .. minhas .. " caixas: " .. rende .. " Merchant's Favor no total.", 1, 0.82, 0, true) end
          end
        end}
    end
  end
  favorDasCaixas = favor
  -- As que a pessoa tem primeiro.
  table.sort(linhas, function(a, b)
    if (a.minhas > 0) ~= (b.minhas > 0) then return a.minhas > 0 end
    return a.id < b.id
  end)
  local cabecalho
  if caixas == 0 then
    cabecalho = "Nenhuma caixa nas bolsas nem no banco\n" .. (todas and "A conta abaixo é de uma caixa de cada tipo." or "Waylaid Crates guardadas aparecem aqui com o enchimento mais barato.")
  else
    cabecalho = B(caixas) .. (caixas == 1 and " caixa" or " caixas") .. "  ·  encher tudo: " .. B(moeda(total))
      .. (favor > 0 and ("  ·  rendem " .. B(favor) .. " Favor") or "")
      .. "\n" .. ((favor > 0 and total > 0) and (moeda(math.floor(total / favor + 0.5)) .. CINZA .. " por ponto de Favor.|r ") or "")
      .. "Enchimento mais barato, já descontado o que você tem guardado."
      .. (semPreco > 0 and (" " .. semPreco .. " sem preço no leilão.") or "")
  end
  if #linhas == 0 then linhas[1] = {esq = CINZA .. "Escolha \"Todos os tipos\", no alto, para ver o custo de cada tipo de caixa.|r"} end
  return cabecalho, linhas
end

-- ---- Aba Guia: o caminho mais barato para subir uma profissão, do nível do personagem ao teto ----
-- D.guia[profissão] = {n = nome em inglês, t = teto, {d = receita, i = item feito, a = amarela, c = cinza,
-- f = feitos por vez, m = {material, quantidade, ...}, q = habilidade que o item da receita exige, e = a mesma
-- estimada (receita de instrutor), r = item que ensina, v = 1 se vendedor da facção o vende}, ...}.
-- D.habilidades["Nome"] = {[profissão] = nível, r = "|receita|receita|"}, pela API da Blizzard.

local comprasDoGuia, guiaCalculado = {}, nil

local function nomeDoItem(id)
  local n = (D.nomes and D.nomes[id]) or (D.cat and D.cat[id] and D.cat[id][1])
  if n then return n end
  local busca = C_Item and C_Item.GetItemNameByID
  if busca then
    local ok, doJogo = pcall(busca, id)
    if ok and type(doJogo) == "string" and doJogo ~= "" then return doJogo end
  end
  return "item " .. id
end

-- O que a API da Blizzard sabe deste personagem. O nome do jogo pode vir sem o sobrenome.
local function minhaFicha()
  local eu = meuNome()
  if eu == "" then return nil end
  for quem, ficha in pairs(D.habilidades or {}) do
    if quem == eu or string.sub(quem, 1, #eu + 1) == eu .. " " then return ficha end
  end
  return nil
end

-- Nível e limite atual na profissão, perguntando ao jogo pelos caminhos que cada versão do cliente tem.
local function habilidadeNoJogo(id, emIngles)
  if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
    local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, id)
    if ok and type(info) == "table" and type(info.skillLevel) == "number" and info.skillLevel > 0 then
      return info.skillLevel, info.maxSkillLevel
    end
  end
  if GetNumSkillLines and GetSkillLineInfo then
    local ok, quantas = pcall(GetNumSkillLines)
    if ok and type(quantas) == "number" then
      for k = 1, quantas do
        local certo, linha, cabecalho, _, nivel, _, _, limite = pcall(GetSkillLineInfo, k)
        if certo and not cabecalho and linha == emIngles and type(nivel) == "number" then return nivel, limite end
      end
    end
  end
  if GetProfessions and GetProfessionInfo then
    local ok, a, b, c, d, e, f = pcall(GetProfessions)
    if ok then
      for _, indice in pairs({a, b, c, d, e, f}) do
        local certo, linha, _, nivel, limite, _, _, numero = pcall(GetProfessionInfo, indice)
        if certo and (numero == id or linha == emIngles) and type(nivel) == "number" then return nivel, limite end
      end
    end
  end
  return nil
end

-- nível, limite atual (se o jogo disse) e de onde veio: "jogo", "api" ou nil (o personagem não tem a profissão).
local function minhaHabilidade(id)
  local g = D.guia and D.guia[id]
  if not g then return nil end
  local nivel, limite = habilidadeNoJogo(id, g.n)
  if nivel then return nivel, limite, "jogo" end
  local ficha = minhaFicha()
  if ficha and ficha[id] then return ficha[id], nil, "api" end
  return nil
end

-- As profissões do guia que o personagem tem; sem nenhuma à vista, todas.
local function profissoesDoGuia()
  local todas, minhas = {}, {}
  for id in pairs(D.guia or {}) do todas[#todas + 1] = id end
  table.sort(todas, function(a, b) return D.guia[a].n < D.guia[b].n end)
  for _, id in ipairs(todas) do
    if minhaHabilidade(id) then minhas[#minhas + 1] = id end
  end
  return #minhas > 0 and minhas or todas
end

-- Chance de ganhar o ponto: certa enquanto a receita está laranja, cai em linha reta do amarelo ao cinza.
local function chanceDePonto(r, nivel)
  if nivel < r.a then return 1 end
  if nivel >= r.c then return 0 end
  return (r.c - nivel) / (r.c - r.a)
end

-- Leilão (ou o scan de hoje do Auctionator) e vendedor NPC: o mais barato dos dois.
local function precoDoMaterial(id)
  local leilao, npc = precoDeCompra(id), D.npc and D.npc[id]
  if npc and (not leilao or npc <= leilao) then return npc, true end
  return leilao, false
end

-- Ponto a ponto, escolhe a receita que dá o ponto pelo menor custo de materiais, descontando o que está
-- guardado. Devolve os passos (pontos seguidos com a mesma receita) e o total.
local function caminhoDoGuia(g, de, comDrop)
  local ficha, estoque, candidatas = minhaFicha(), {}, {}
  local function guardado(id)
    if estoque[id] == nil then estoque[id] = tenho(id) end
    return estoque[id]
  end
  for _, r in ipairs(g) do
    local sei = ficha ~= nil and ficha.r ~= nil and string.find(ficha.r, "|" .. r.d .. "|", 1, true) ~= nil
    local precoDaReceita = r.r and D.itens[r.r] and D.itens[r.r].m or nil
    -- Sem "incluir drops": só o que se resolve na cidade (já sabe, instrutor, vendedor ou receita à venda agora).
    if comDrop or sei or not r.r or r.v or precoDaReceita then
      local c = {r = r, sei = sei, aprende = sei and 0 or (r.q or r.e or 1), precos = {}, doNpc = {},
        precoDaReceita = (not sei and not r.v) and precoDaReceita or nil}
      for k = 1, #r.m, 2 do c.precos[k], c.doNpc[k] = precoDoMaterial(r.m[k]) end
      candidatas[#candidatas + 1] = c
    end
  end
  -- Custo de fabricar "vezes" vezes agora: o que sai do bolso (só o que falta comprar) e o valor de mercado
  -- de tudo o que se gasta, guardado ou não. nil se falta material sem preço.
  -- A escolha da receita usa o valor de mercado: material guardado não é de graça, dava para vender. Sem
  -- isso, quem tem pano sobrando era mandado fabricar com 10% de chance de ponto "porque não custa nada".
  local function custo(c, vezes)
    local bolso, mercado = 0, 0
    for k = 1, #c.r.m, 2 do
      local precisa = c.r.m[k + 1] * vezes
      local falta = math.max(0, precisa - guardado(c.r.m[k]))
      if falta > 0 and not c.precos[k] then return nil end
      bolso = bolso + falta * (c.precos[k] or 0)
      mercado = mercado + precisa * (c.precos[k] or 0)
    end
    return bolso, mercado
  end
  local passos, total, semPreco, volta, adotadas, atual = {}, 0, 0, 0, {}, nil
  for nivel = de, (g.t or 300) - 1 do
    local melhor, valorDaMelhor, custoDaMelhor, vezesDaMelhor
    local travadas = {}
    for _, c in ipairs(candidatas) do
      if c.aprende <= nivel then
        local chance = chanceDePonto(c.r, nivel)
        if chance > 0 then
          local vezes = 1 / chance
          local preco, valor = custo(c, vezes)
          if preco then
            -- A receita comprada no leilão pesa na escolha, repartida pelos pontos em que ainda serve.
            if c.precoDaReceita and not adotadas[c] then valor = valor + c.precoDaReceita / math.max(1, (c.r.c - nivel) * 0.6) end
            -- Trocar de receita só quando compensa de verdade: evita um vaivém de um ponto.
            if c == atual then valor = valor * 0.95 end
            if not valorDaMelhor or valor < valorDaMelhor then melhor, valorDaMelhor, custoDaMelhor, vezesDaMelhor = c, valor, preco, vezes end
          elseif chance == 1 and #travadas < 3 then
            travadas[#travadas + 1] = c
          end
        end
      end
    end
    local ultimo = passos[#passos]
    if melhor then
      local p = ultimo
      if not p or p.c ~= melhor then
        p = {c = melhor, de = nivel, vezes = 0, custo = 0, compras = {}, usa = {}}
        passos[#passos + 1] = p
        if melhor.precoDaReceita and not adotadas[melhor] then
          p.receita = melhor.precoDaReceita
          total = total + p.receita
        end
        adotadas[melhor] = true
      end
      for k = 1, #melhor.r.m, 2 do
        local id, precisa = melhor.r.m[k], melhor.r.m[k + 1] * vezesDaMelhor
        local doEstoque = math.min(guardado(id), precisa)
        estoque[id] = estoque[id] - doEstoque
        p.usa[id] = (p.usa[id] or 0) + precisa
        if precisa > doEstoque then p.compras[id] = (p.compras[id] or 0) + precisa - doEstoque end
      end
      p.ate, p.vezes, p.custo = nivel + 1, p.vezes + vezesDaMelhor, p.custo + custoDaMelhor
      total, atual = total + custoDaMelhor, melhor
    else
      -- Nada com preço neste ponto: o trecho fica em aberto, com as receitas que serviriam.
      if not ultimo or not ultimo.aberto then
        ultimo = {aberto = true, de = nivel, travadas = travadas}
        passos[#passos + 1] = ultimo
      end
      ultimo.ate, semPreco, atual = nivel + 1, semPreco + 1, nil
    end
  end
  -- O que volta vendendo o que se fabrica, sem contar mais do que o leilão absorve num dia.
  for _, p in ipairs(passos) do
    if p.c then
      local i = D.itens[p.c.r.i]
      if i and i.m and i.d and i.d > 0 then
        p.volta = math.floor(math.min(p.vezes * (p.c.r.f or 1), i.d) * i.m * (1 - TAXA))
        volta = volta + p.volta
      end
    end
  end
  return passos, total, semPreco, volta
end

local function linhasDoGuia()
  comprasDoGuia = {}
  local lista = profissoesDoGuia()
  if #lista == 0 then
    return "O guia de profissões ainda não chegou neste arquivo de preços. Recarregue daqui a pouco.", {}
  end
  local id = opcoes.guiaProf
  local valida = false
  for _, p in ipairs(lista) do if p == id then valida = true end end
  if not valida then id = lista[1]; opcoes.guiaProf = id end
  local g = D.guia[id]
  local nivel, limite, fonte = minhaHabilidade(id)
  local teto = g.t or 300
  local de = math.max(1, math.min(nivel or 1, teto))
  -- emDestaque: a profissão escolhida e o nível, em destaque; onde: a ressalva sobre de onde veio o nível.
  local emDestaque, onde = B(g.n) .. "  ·  nível " .. B(nivel or 1), ""
  if not nivel then onde = "Não achei esta profissão no personagem; o caminho começa do 1."
  elseif fonte == "api" then onde = "Nível pela Blizzard: pode estar atrasado." end
  if de >= teto then
    return emDestaque .. "  ·  já está no teto (" .. teto .. ")\nNada a subir nesta profissão. Escolha outra, no alto."
      .. (onde ~= "" and (" " .. onde) or ""), {}
  end
  -- Refazer a conta a cada rolagem seria desperdício: vale por alguns segundos.
  local chave = id .. ":" .. de .. ":" .. tostring(opcoes.guiaComDrop)
  local agora = GetTime and GetTime() or 0
  if not guiaCalculado or guiaCalculado.chave ~= chave or agora - guiaCalculado.quando > 5 or agora < guiaCalculado.quando then
    local passos, total, semPreco, volta = caminhoDoGuia(g, de, opcoes.guiaComDrop)
    guiaCalculado = {chave = chave, quando = agora, passos = passos, total = total, semPreco = semPreco, volta = volta}
  end
  local c = guiaCalculado
  local linhas, somadas = {}, {}
  for _, p in ipairs(c.passos) do
    local faixa = OURO .. p.de .. "-" .. p.ate .. "|r  "
    if p.aberto then
      local nomes = {}
      for _, t in ipairs(p.travadas) do nomes[#nomes + 1] = nomeDoItem(t.r.i) end
      linhas[#linhas + 1] = {esq = faixa .. CINZA .. "sem material à venda|r", meio = CINZA .. "?|r",
        dir = CINZA .. (#nomes > 0 and table.concat(nomes, ", ") or "nenhuma receita disponível") .. "|r",
        dica = function(dica)
          dica:AddLine("Do " .. p.de .. " ao " .. p.ate .. ": sem caminho com preço")
          dica:AddLine("Nenhuma receita deste trecho tem todos os materiais à venda no leilão ou no vendedor. Estas serviriam, com o material conseguido por conta própria:", 0.6, 0.6, 0.6, true)
          for _, t in ipairs(p.travadas) do
            local falta = {}
            for k = 1, #t.r.m, 2 do
              if not t.precos[k] then falta[#falta + 1] = nomeDoItem(t.r.m[k]) end
            end
            dica:AddDoubleLine(nomeDoItem(t.r.i), "falta preço de: " .. table.concat(falta, ", "), 1, 1, 1, 1, 0.5, 0.5)
          end
          if #p.travadas == 0 then dica:AddLine("Nenhuma receita laranja aqui entre as permitidas. Tente \"Incluir drops\".", 1, 0.5, 0.5, true) end
        end}
    else
      local r, vezes = p.c.r, math.ceil(p.vezes - 0.001)
      local origem
      if p.c.sei then origem = VERDE .. "você já sabe|r"
      elseif not r.r then origem = "Instrutor" .. (r.e and (CINZA .. " (por volta do " .. r.e .. ")|r") or "")
      else
        local onde = D.itens[r.r] and D.itens[r.r].o
        if r.v then
          -- "vendido por Fulano (Mapa), Beltrano...": o primeiro basta aqui; a dica mostra todos.
          local quem = onde and (string.match(onde, "^vendido por ([^%(;,]+%b())") or string.match(onde, "^vendido por ([^;,]+)"))
          origem = "Vendedor" .. (quem and (": " .. quem) or "")
        elseif p.c.precoDaReceita then origem = "Receita no leilão: " .. moeda(p.c.precoDaReceita)
        else origem = "|cffff8040Drop ou missão|r" .. (onde and (": " .. string.sub(string.match(onde, "^[^;]+") or onde, 1, 60)) or "") end
      end
      -- O custo usa o menor anúncio; se o passo pede mais do que há à venda, o preço real será maior.
      local pouco = false
      for k = 1, #r.m, 2 do
        local item = r.m[k]
        local i = D.itens[item]
        if (p.compras[item] or 0) > 0 and not p.c.doNpc[k] and i and i.q and p.compras[item] > i.q then pouco = true end
      end
      for item, quanto in pairs(p.compras) do somadas[item] = (somadas[item] or 0) + quanto end
      if p.receita then somadas[r.r] = 1 end
      linhas[#linhas + 1] = {id = r.i, passo = p,
        esq = faixa .. vezes .. "x " .. nomeDoItem(r.i),
        meio = (p.custo + (p.receita or 0)) > 0 and ((pouco and "|cffff8040≥ |r" or "") .. moeda(math.floor(p.custo + (p.receita or 0) + 0.5))) or (VERDE .. "já tem tudo|r"),
        dir = origem,
        dica = function(dica)
          dica:AddLine(nomeDoItem(r.i))
          dica:AddLine("Do " .. p.de .. " ao " .. p.ate .. ": cerca de " .. vezes .. " fabricações.", 1, 0.82, 0, true)
          local noInicio, noFim = chanceDePonto(r, p.de), chanceDePonto(r, p.ate - 1)
          if noFim >= 1 then dica:AddLine("Laranja o trecho todo: cada fabricação dá um ponto.", 0.6, 0.6, 0.6, true)
          else dica:AddLine(string.format("Chance de ponto: %d%% no começo, %d%% no fim (amarela aos %d, cinza aos %d).",
            math.floor(noInicio * 100 + 0.5), math.floor(noFim * 100 + 0.5), r.a, r.c), 0.6, 0.6, 0.6, true) end
          dica:AddLine(" ")
          for k = 1, #r.m, 2 do
            local item = r.m[k]
            local usa, compra = math.ceil((p.usa[item] or 0) - 0.001), math.ceil((p.compras[item] or 0) - 0.001)
            local preco = p.c.precos[k]
            local aVenda = D.itens[item] and D.itens[item].q
            if compra > 0 and not p.c.doNpc[k] and aVenda and compra > aVenda then
              dica:AddLine("Só há " .. aVenda .. " " .. nomeDoItem(item) .. " à venda: comprar " .. compra .. " vai custar mais que o estimado.", 1, 0.5, 0.25, true)
            end
            dica:AddDoubleLine(usa .. " " .. nomeDoItem(item) .. (compra < usa and (" (tem " .. (usa - compra) .. ")") or ""),
              compra == 0 and "guardado" or (preco and (moeda(math.floor(compra * preco + 0.5)) .. (p.c.doNpc[k] and " no NPC" or "")) or "sem preço"),
              1, 1, 1, 1, 1, 1)
          end
          dica:AddLine(" ")
          if p.c.sei then dica:AddLine("Receita: este personagem já sabe.", 0.25, 1, 0.25, true)
          elseif not r.r then
            dica:AddLine("Receita: sem item que a ensine nos dados; em geral é do instrutor." .. (r.e and (" Nível de aprender estimado em " .. r.e .. ": o jogo não publica esse número.") or ""), 1, 1, 1, true)
          else
            local i = D.itens[r.r]
            dica:AddLine("Receita: " .. nomeDoItem(r.r) .. (r.q and (" (exige " .. r.q .. ")") or (r.e and (" (exige por volta de " .. r.e .. ")") or "")), 1, 1, 1, true)
            if i and i.o then dica:AddLine("Onde: " .. i.o, 0.6, 0.8, 1, true) else dica:AddLine("Onde: origem desconhecida nos dados.", 0.6, 0.6, 0.6, true) end
            if p.receita then dica:AddLine("No leilão agora por " .. moeda(p.receita) .. " (somado ao custo).", 0.6, 0.6, 0.6, true)
            elseif r.v then dica:AddLine("O preço do vendedor não está nos dados e não entra no custo.", 0.6, 0.6, 0.6, true) end
          end
          if p.volta and p.volta > 0 then dica:AddLine("Vendendo o que fabricar volta até " .. moeda(p.volta) .. " (no máximo um dia de vendas).", 0.6, 0.6, 0.6, true) end
        end}
    end
  end
  for item, quanto in pairs(somadas) do comprasDoGuia[#comprasDoGuia + 1] = {id = item, nome = nomeDoItem(item), q = math.ceil(quanto - 0.001)} end
  table.sort(comprasDoGuia, function(a, b) return a.nome < b.nome end)
  local cabecalho = emDestaque .. " → " .. teto .. "  ·  " .. B(moeda(math.floor(c.total + 0.5))) .. " a comprar"
    .. "\nO caminho mais barato."
    .. ((limite and limite < teto) and (" Limite " .. limite .. ": treine no instrutor.") or "")
    .. (c.semPreco > 0 and (" Fora " .. c.semPreco .. " pontos sem material à venda.") or "")
    .. (c.volta > 0 and (" Revendendo, volta até " .. moeda(c.volta) .. ".") or "")
    .. (onde ~= "" and (" " .. onde) or "")
  return cabecalho, linhas
end

-- Materiais de um passo (o escolhido) ou do caminho inteiro, só o que precisa ser comprado.
local function comprasDoPasso(p)
  local termos = {}
  for item, quanto in pairs(p.compras) do termos[#termos + 1] = {nome = nomeDoItem(item), q = math.ceil(quanto - 0.001)} end
  if p.receita then termos[#termos + 1] = {nome = nomeDoItem(p.c.r.r), q = 1} end
  table.sort(termos, function(a, b) return a.nome < b.nome end)
  return termos
end

-- ---- O que o Merchant's Favor compra ----
-- Os preços em Favor não estão em base nenhuma: o addon os lê do próprio vendedor, na primeira vez que a
-- pessoa o abre, e guarda em GoblinomicsOpcoes.favor[item] = {n = nome, c = custo, v = vendedor, p = cobre}.

local MOEDA_DO_FAVOR = 3402

-- Saldo e nome da moeda; nil se o jogo não informa.
local function favorQueTenho()
  if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, MOEDA_DO_FAVOR)
    if ok and type(info) == "table" and type(info.quantity) == "number" then return info.quantity, info.name end
  end
  if GetCurrencyInfo then
    local ok, comoSeChama, quanto = pcall(GetCurrencyInfo, MOEDA_DO_FAVOR)
    if ok and type(quanto) == "number" then return quanto, comoSeChama end
  end
  return nil
end

-- Com o vendedor aberto: guarda o que ele cobra em Merchant's Favor. Devolve quantos itens novos leu.
local function lerPrecosEmFavor()
  if not GetMerchantNumItems or not GetMerchantItemLink or not GetMerchantItemCostInfo or not GetMerchantItemCostItem then return 0 end
  if type(GoblinomicsOpcoes) ~= "table" then return 0 end
  local _, comoSeChama = favorQueTenho()
  local vendedor = UnitName and UnitName("npc") or nil
  local novos = 0
  -- Para diagnóstico: o que este vendedor mostrou (itens, quantos sem link ainda, em que moedas cobra).
  local visto = {itens = GetMerchantNumItems(), semLink = 0, comCusto = 0, emFavor = 0, moedas = {}, q = time and time() or nil}
  for k = 1, GetMerchantNumItems() do
    local link = GetMerchantItemLink(k)
    local id = link and tonumber(string.match(link, "item:(%d+)"))
    if not id then visto.semLink = visto.semLink + 1 end
    local quantos = id and GetMerchantItemCostInfo(k) or 0
    if type(quantos) == "number" and quantos > 0 then visto.comCusto = visto.comCusto + 1 end
    for c = 1, (type(quantos) == "number" and quantos or 0) do
      local _, valor, linkDoCusto, nomeDoCusto = GetMerchantItemCostItem(k, c)
      visto.moedas[tostring(nomeDoCusto or (linkDoCusto and string.match(linkDoCusto, "%[(.-)%]")) or "?")] = true
      local emFavor = (type(linkDoCusto) == "string" and string.find(linkDoCusto, "currency:" .. MOEDA_DO_FAVOR .. "%D") ~= nil)
        or (comoSeChama ~= nil and nomeDoCusto == comoSeChama) or nomeDoCusto == "Merchant's Favor"
      if emFavor and type(valor) == "number" and valor > 0 then
        visto.emFavor = visto.emFavor + 1
        GoblinomicsOpcoes.favor = GoblinomicsOpcoes.favor or {}
        if not GoblinomicsOpcoes.favor[id] then novos = novos + 1 end
        local cobre = G.precoEmCobreNoVendedor and G.precoEmCobreNoVendedor(k) or nil
        GoblinomicsOpcoes.favor[id] = {n = string.match(link, "%[(.-)%]"), c = valor, v = vendedor, p = (cobre and cobre > 0) and cobre or nil,
          q = time and time() or nil}
      end
    end
  end
  -- Só guarda o diagnóstico de vendedor que cobra em alguma moeda (os comuns, só em ouro, não interessam).
  if vendedor and (visto.comCusto > 0 or visto.semLink > 0) then
    local nomes = {}
    for nomeDaMoeda in pairs(visto.moedas) do nomes[#nomes + 1] = nomeDaMoeda end
    table.sort(nomes)
    visto.moedas = table.concat(nomes, ", ")
    GoblinomicsOpcoes.vendedoresVistos = GoblinomicsOpcoes.vendedoresVistos or {}
    GoblinomicsOpcoes.vendedoresVistos[vendedor] = visto
  end
  return novos, visto.semLink
end
G.lerPrecosEmFavor = lerPrecosEmFavor

-- O personagem tem a profissão? Vale também para as que o Guia não cobre (Encantamento, por exemplo).
local ID_DA_PROFISSAO = {Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333, Engineering = 202,
  ["First Aid"] = 129, Fishing = 356, Leatherworking = 165, Tailoring = 197}

local function tenhoAProfissao(emIngles)
  local id = ID_DA_PROFISSAO[emIngles]
  if not id then return false end
  if D.guia and D.guia[id] then return minhaHabilidade(id) ~= nil end
  return habilidadeNoJogo(id, emIngles) ~= nil
end

-- O jogo diz na dica do item de receita quando o personagem já a aprendeu ("Already known"). Uma dica escondida
-- lê essa linha; o resultado vale por um minuto. Devolve true, false ou nil (o jogo ainda não tem o item à mão).
local varredura, jaSei = nil, {}

local function seiPeloJogo(idDaReceita)
  local guardado = jaSei[idDaReceita]
  if guardado and relogio() - guardado.t < 60 then return guardado.v end
  local marca = ITEM_SPELL_KNOWN
  if not marca or not idDaReceita then return nil end
  if varredura == nil then
    local ok, dica = pcall(CreateFrame, "GameTooltip", "GoblinomicsVarredura", nil, "GameTooltipTemplate")
    varredura = (ok and dica) or false
  end
  if not varredura then return nil end
  local resposta
  pcall(function()
    varredura:SetOwner(UIParent or WorldFrame, "ANCHOR_NONE")
    varredura:ClearLines()
    varredura:SetHyperlink("item:" .. idDaReceita)
    local linhas = varredura:NumLines() or 0
    if linhas > 0 then
      resposta = false
      for n = 1, linhas do
        local campo = _G["GoblinomicsVarreduraTextLeft" .. n]
        if campo and campo:GetText() == marca then resposta = true end
      end
    end
    varredura:Hide()
  end)
  if resposta ~= nil then jaSei[idDaReceita] = {v = resposta, t = relogio()} end
  return resposta
end
G.seiPeloJogo = seiPeloJogo

-- Reputação com a facção do Favor que o vendedor exige (só a lista publicada sabe; o jogo não informa ao addon).
local REPUTACAO = {"Amistoso", "Honrado", "Reverenciado", "Exaltado"}

local function linhasDasRecompensas()
  linhasDasCaixas(false)   -- só para saber quanto Favor as caixas guardadas rendem
  local saldo = favorQueTenho()
  local depois = (saldo or 0) + favorDasCaixas
  local linhas = {}
  -- A lista publicada (D.favor, lida no jogo por quem a enviou) e, por cima, o que este jogador leu nos vendedores.
  local precos, proprios = {}, 0
  for id, r in pairs(D.favor or {}) do
    if type(id) == "number" and type(r) == "table" then precos[id] = r end
  end
  for id, r in pairs((type(GoblinomicsOpcoes) == "table" and GoblinomicsOpcoes.favor) or {}) do
    if type(r) == "table" and r.c then precos[id] = r; proprios = proprios + 1 end
  end
  local publicada = D.favor and D.favor.d
  -- A profissão vem da lista publicada; uma leitura própria sem ela herda a do mesmo vendedor.
  local doVendedor = {}
  for _, r in pairs(D.favor or {}) do
    if type(r) == "table" and r.f and r.v then doVendedor[r.v] = r.f end
  end
  local ficha = minhaFicha()
  for id, r in pairs(precos) do
    local cor = (saldo and r.c <= saldo) and VERDE or (r.c <= depois and saldo and OURO or CINZA)
    -- O que a receita ensina (da lista publicada) dá o lucro de fabricar e as vendas por dia do item feito.
    local pub = D.favor and type(D.favor[id]) == "table" and D.favor[id] or nil
    local feito, receita = r.e or (pub and pub.e), r.r or (pub and pub.r)
    local f = feito and D.itens[feito]
    local lucro, porDia = f and f.l, f and f.d
    -- Já sabe: o que o jogo diz agora, ou, sem resposta dele, a última leitura da Blizzard.
    local sei = G.seiPeloJogo(id) == true
      or (receita and ficha and type(ficha.r) == "string" and string.find(ficha.r, "|" .. receita .. "|", 1, true) ~= nil) or false
    local dir
    if sei then
      dir = CINZA .. "você já sabe|r"
    elseif lucro and porDia then
      dir = (lucro > 0 and (VERDE .. "+" .. moeda(lucro)) or ("|cffff6060-" .. moeda(-lucro))) .. "|r" .. CINZA .. " × ~" .. numero(porDia, true) .. "/dia|r"
    elseif feito then
      dir = CINZA .. "sem preço no leilão|r"
    else
      dir = CINZA .. (r.v or "") .. "|r"
    end
    linhas[#linhas + 1] = {id = id, custo = r.c, nome = r.n or nome(id), vendedor = r.v, sei = sei,
      k = {nil, r.c, (lucro and porDia) and lucro * porDia or -1e12},
      rende = (lucro and porDia and lucro > 0 and not sei) and lucro * porDia or nil,
      profissao = r.f or (pub and pub.f) or doVendedor[r.v or ""] or "Outros",
      esq = r.n or nome(id),
      doGuia = (not r.q and r.g) and true or false,
      -- A dica mostra o item que a receita ensina (com os preços dele), e embaixo de qual receita se trata.
      dica = feito and function(dica)
        local ok = pcall(dica.SetHyperlink, dica, "item:" .. feito)
        if not ok then dica:AddLine(nome(feito)) end
        dica:AddLine(" ")
        dica:AddLine("Ensinado por: " .. (r.n or nome(id)), 1, 0.82, 0, true)
        dica:AddLine(r.c .. " Merchant's Favor" .. ((REPUTACAO[r.rep or (pub and pub.rep) or 0]) and (" · exige " .. REPUTACAO[r.rep or (pub and pub.rep)]) or "")
          .. (r.v and (" · " .. r.v) or ""), 1, 1, 1, true)
      end or nil,
      meio = cor .. r.c .. " Favor|r" .. (r.p and (CINZA .. " + |r" .. moeda(r.p)) or "")
        .. ((REPUTACAO[r.rep or (pub and pub.rep) or 0]) and (CINZA .. " · " .. REPUTACAO[r.rep or (pub and pub.rep)] .. "|r") or ""),
      dir = dir}
  end
  -- Uma seção por profissão: primeiro as que este personagem tem, depois as outras, em ordem alfabética.
  local minhas, total = {}, #linhas
  for _, l in ipairs(linhas) do
    if minhas[l.profissao] == nil then minhas[l.profissao] = tenhoAProfissao(l.profissao) end
  end
  -- O filtro do rodapé: só as profissões deste personagem.
  if opcoes.favorSoMinhas then
    local filtradas = {}
    for _, l in ipairs(linhas) do
      if minhas[l.profissao] then filtradas[#filtradas + 1] = l end
    end
    linhas = filtradas
  end
  table.sort(linhas, function(a, b)
    if a.profissao ~= b.profissao then
      local ma, mb = minhas[a.profissao] and 0 or 1, minhas[b.profissao] and 0 or 1
      if ma ~= mb then return ma < mb end
      -- "Outros" por último.
      if (a.profissao == "Outros") ~= (b.profissao == "Outros") then return b.profissao == "Outros" end
      return a.profissao < b.profissao
    end
    if a.custo ~= b.custo then return a.custo < b.custo end
    return a.nome < b.nome
  end)
  local quantos, vendedorDa = {}, {}
  for _, l in ipairs(linhas) do
    quantos[l.profissao] = (quantos[l.profissao] or 0) + 1
    -- O vendedor entra no título quando a seção inteira é de um só.
    if vendedorDa[l.profissao] == nil then vendedorDa[l.profissao] = l.vendedor or false
    elseif vendedorDa[l.profissao] ~= l.vendedor then vendedorDa[l.profissao] = false end
  end
  -- Seção em que nada foi lido no jogo ainda: os preços vêm do guia.
  local soDoGuia = {}
  for _, l in ipairs(linhas) do
    if soDoGuia[l.profissao] == nil then soDoGuia[l.profissao] = true end
    if not l.doGuia then soDoGuia[l.profissao] = false end
  end
  local comTitulos, atual = {}, nil
  for _, l in ipairs(linhas) do
    if l.profissao ~= atual then
      atual = l.profissao
      comTitulos[#comTitulos + 1] = {titulo = atual .. (minhas[atual] and " (sua profissão)" or "")
        .. (vendedorDa[atual] and ("  ·  " .. vendedorDa[atual]) or "") .. "  ·  " .. quantos[atual] .. (quantos[atual] == 1 and " item" or " itens")
        .. (soDoGuia[atual] and (CINZA .. "  ·  preços do guia, não lidos no jogo|r") or "")}
    end
    comTitulos[#comTitulos + 1] = l
  end
  local semTitulos = #linhas
  if opcoes.favorPorLucro then
    -- Uma lista só: o que mais rende por dia primeiro (lucro de uma fabricação × vendas por dia do item);
    -- depois o que não tem preço no leilão e, por último, o que o personagem já sabe.
    table.sort(linhas, function(a, b)
      if a.sei ~= b.sei then return b.sei end
      if (a.rende or -1) ~= (b.rende or -1) then return (a.rende or -1) > (b.rende or -1) end
      if a.custo ~= b.custo then return a.custo < b.custo end
      return a.nome < b.nome
    end)
  else
    linhas = comTitulos
  end
  local cabecalho = (saldo and (B(saldo) .. " Favor" .. (favorDasCaixas > 0 and ("  ·  com as caixas, " .. B(depois)) or ""))
      or "Saldo de Merchant's Favor não lido")
    .. "  ·  " .. (opcoes.favorSoMinhas and "só suas profissões" or "todas as profissões")
    .. "  ·  " .. (opcoes.favorPorLucro and "pelo que mais rende" or "por profissão") .. "\n"
  if semTitulos == 0 and total > 0 then
    return cabecalho .. "Nenhuma recompensa da lista é das profissões deste personagem. Escolha \"Todas\", no alto, para ver a lista inteira.", {}
  end
  if semTitulos == 0 then
    return cabecalho .. "Abra uma vez o vendedor que aceita Merchant's Favor: a lista dele aparece aqui.", {}
  end
  return cabecalho .. VERDE .. "Verde|r: dá agora. " .. OURO .. "Dourado|r: entregando as caixas."
    .. (opcoes.favorPorLucro and " Por lucro estimado." or "")
    .. (publicada and (" Lista lida no jogo em " .. publicada .. ".") or " Lista dos vendedores que você abriu."), linhas
end

local function linhaDeReceita(r)
  return {id = r.id, esq = nome(r.id), meio = VERDE .. "+" .. moeda(r.i.l) .. "|r",
    dir = CINZA .. r.f.p .. " · ~" .. numero(r.i.d, true) .. "/dia|r", receita = r,
    k = {nil, r.i.l, r.i.d}, busca = r.f.q}
end

local function linhaDeOferta(id)
  local i = D.itens[id]
  if not i or not i.m or not i.h then return nil end
  local pct = math.floor((i.m - i.h) / i.h * 100 + 0.5)
  return {id = id, esq = nome(id), meio = moeda(i.m) .. VERDE .. " (" .. pct .. "%)|r",
    dir = CINZA .. "média " .. moeda(i.h) .. CINZA .. " · ~" .. numero(i.d or 0, true) .. "/dia|r",
    k = {nil, i.m, i.d or 0}}
end

local function linhaDeMapa(m, posicao, aqui)
  -- Até três nomes, enquanto couberem na coluna; o resto vira "+N".
  local nomes, letras = {}, 0
  for k = 1, math.min(3, #m.itens) do
    local n = nome(m.itens[k].id)
    if k > 1 and letras + #n > 30 then break end
    nomes[#nomes + 1] = n
    letras = letras + #n + 2
  end
  local marca = aqui and (VERDE .. "> " .. posicao .. ". ") or (CINZA .. posicao .. ". |r")
  -- Na pesca, o que importa ao lado do mapa é o nível de pesca da área, e não o nível dos monstros.
  local aoLado = m.nv
  if m.tipo == "p" then aoLado = m.quantos and ("pesca " .. m.quantos) or "" end
  -- Mapa em que metade ou mais das criaturas só tem dado observado no Forever (a mesma regra do site).
  local doForever = m.forever and m.quantos and m.forever * 2 >= m.quantos
  if doForever then aoLado = aoLado .. "|r " .. OURO .. "Forever" end
  return {k = {m.z, m.media, nil}, esq = marca .. (aqui and "" or BRANCO) .. m.z .. "|r" .. (aoLado ~= "" and (CINZA .. " " .. aoLado .. "|r") or ""),
    meio = moeda(m.media), dir = CINZA .. table.concat(nomes, ", ") .. (#m.itens > #nomes and (" +" .. (#m.itens - #nomes)) or "") .. "|r",
    dica = function(dica)
      dica:AddLine(m.z)
      if not m.comPesos then
        for _, item in ipairs(m.itens) do dica:AddDoubleLine(nome(item.id), moeda(item.valor), 1, 1, 1, 1, 1, 1) end
        dica:AddLine("Valor por unidade, sem a taxa do leilão.", 0.6, 0.6, 0.6, true)
        return
      end
      local acao = m.tipo == "p" and "peixes fisgados" or "criaturas esfoladas"
      if m.tipo == "c" and m.quantos then dica:AddLine(m.quantos .. " criaturas esfoláveis no mapa", 1, 1, 1) end
      if m.forever then dica:AddLine(m.forever .. " delas só têm dado observado no Forever", 1, 1, 1) end
      if m.tipo == "p" and m.quantos then
        dica:AddLine("Nível de pesca da área: " .. m.quantos .. " (com " .. (m.quantos + 95) .. " o peixe não escapa)", 1, 1, 1, true)
      end
      dica:AddLine("A cada 100 " .. acao .. ":", 0.78, 0.78, 0.78)
      for k, item in ipairs(m.itens) do
        if k > 12 then dica:AddLine("+" .. (#m.itens - 12) .. " outros", 0.6, 0.6, 0.6) break end
        dica:AddDoubleLine(numero(item.peso * 100, true) .. " " .. nome(item.id) .. CINZA .. " × " .. moeda(item.valor) .. "|r", moeda(item.rende * 100), 1, 1, 1, 1, 1, 1)
      end
      dica:AddDoubleLine(OURO .. "Em média, por " .. (m.tipo == "p" and "peixe" or "criatura") .. "|r", OURO .. moeda(m.media) .. "|r")
      dica:AddLine("Só entra o que tem venda no leilão; preço sem a taxa de 5%, o menor entre o de agora e a média de 7 dias.", 0.6, 0.6, 0.6, true)
      if doForever then
        dica:AddLine("Chances observadas por jogadores no Forever (Drop Tables); em parte das criaturas a amostra é pequena.", 1, 0.82, 0, true)
      elseif m.forever then
        dica:AddLine("Chances do WoW Classic (CMaNGOS), que batem com o medido no Forever; nas criaturas novas, só o observado no Forever.", 1, 0.82, 0, true)
      else
        dica:AddLine(m.tipo == "p" and "Chances da base do CMaNGOS, do WoW Classic: não foram conferidas no Forever."
          or "Chances do WoW Classic (CMaNGOS); onde jogadores mediram no Forever (Drop Tables), as duas batem.", 1, 0.82, 0, true)
      end
    end}
end

local function mapasComAqui(tipo)
  local lista, a, b = mapas(tipo), zonaAtual()
  local linhas = {}
  for posicao, m in ipairs(lista) do
    local aqui = m.z == a or m.z == b
    local linha = linhaDeMapa(m, posicao, aqui)
    -- O mapa em que a pessoa está sobe para o topo.
    if aqui then table.insert(linhas, 1, linha) else linhas[#linhas + 1] = linha end
  end
  return linhas
end

-- Couros e peixes: só o valor. Do mais caro para o mais barato; sem anúncio vai para o fim.
local function linhasDeValor(ids)
  local linhas = {}
  for _, id in ipairs(ids or {}) do
    local i = D.itens[id]
    local preco = i and i.m
    linhas[#linhas + 1] = {id = id, preco = preco or -1, esq = nome(id), k = {nil, preco or -1, (i and i.d) or 0},
      meio = preco and moeda(math.floor(preco * (1 - TAXA) + 0.5)) or (CINZA .. "sem anúncio|r"),
      dir = CINZA .. ((i and i.h) and ("média " .. moeda(i.h) .. CINZA .. " · ") or "")
        .. ((i and i.d) and ("~" .. numero(i.d, true) .. "/dia") or "sem venda vista") .. "|r"}
  end
  table.sort(linhas, function(a, b)
    if a.preco ~= b.preco then return a.preco > b.preco end
    return a.id < b.id
  end)
  return linhas
end

-- A aba Coleta passa por ervas, minérios, couros e peixes.

-- ---- Guia rápido ----
-- Texto curto de uso, aberto pelo botão "Ajuda" do título. Uma frase por linha: a lista não quebra texto.
local FAVORITOS_NO_RESUMO = 5
local AJUDA = {
  {"Começando",
    "Moeda no minimapa: clique abre esta janela; clique direito recarrega; arrastar muda de lugar.",
    "Os preços chegam sozinhos a cada hora, mas o jogo só os lê ao entrar ou ao recarregar.",
    "Passe o mouse em qualquer item do jogo: preço, média, vendas e lucro aparecem na dica."},
  {"Favoritos",
    "Passe o mouse numa linha e clique na estrela, ou clique direito na linha.",
    "Os favoritos ficam no alto do Resumo, com a mudança de preço desde a última visita.",
    "O Resumo mostra 5; o botão do rodapé mostra todos."},
  {"As abas",
    "Leilão: busca nos preços publicados, com filtros; manda o item escolhido ao Auctionator.",
    "Ofertas: o que está bem abaixo da média de 7 dias e tem saída.",
    "NPC: o que está no leilão por menos do que um vendedor paga, com o lucro de comprar tudo.",
    "\"A conferir\" na aba NPC: abaixo do preço de NPC há 7 dias; o preço do cadastro pode estar errado.",
    "Profissões: receitas com lucro; no alto, escolha entre as que você sabe e todas.",
    "Com \"Todas\", digitar no filtro o nome de alguém da guilda mostra o que essa pessoa faz.",
    "\"Encantamentos da guilda\": o que não vira item, com os materiais e quem sabe; o filtro aceita um nome.",
    "O lucro conta a venda pelo menor entre o preço de agora e a média de 7 dias, para não inflar.",
    "Lista de compras: em Profissões, \"Pôr a escolhida na lista\"; \"Lista de compras\" soma os materiais.",
    "Guia: o caminho mais barato para subir uma profissão, contando o que você já tem.",
    "Caixas: o enchimento mais barato das Waylaid Crates que você tem.",
    "Favor: o que o Merchant's Favor compra, por profissão; filtra pelas suas e ordena pelo que mais rende.",
    "Coleta: os melhores mapas para ervas, minérios, couros e peixes; escolha no alto.",
    "Na linha de um mapa, o mouse mostra todos os materiais dele. O que nasce em cada mapa vem da QuestieDB.",
    "Peixes usam chances do WoW Classic (CMaNGOS), não conferidas no Forever. Couros também usam o Classic,",
    "que bate com o medido no Forever (Drop Tables); nos mapas marcados \"Forever\" vale só o observado lá.",
    "Rotas sugeridas: por mapa, o que colher agora (ervas ou minérios) e o ouro por hora estimado.",
    "Com os addons Routes e GatherMate2, usa os seus nós, mostra as rotas salvas e cria a rota no Routes.",
    "Sessão de farm: mede o ouro por hora de verdade, as unidades por nó e o renascimento.",
    "Para ver a rota em volta do personagem, use o addon FarmHud: ele mostra as linhas do Routes.",
    "As rotas contam o relevo do jogo: sobem direto o que a montaria sobe e contornam parede e penhasco.",
    "Botão Ajustes, no alto: rotas (inimigos, agrupar, nós nascidos, montaria), pesca, FarmHud e coleta de dados.",
    "Dentro dos Ajustes, o botão do rodapé abre avisos, aparência da janela e a troca de favoritos com o site."},
  {"Como ler as listas",
    "Rotas: ordem por ouro por hora, sem os nós raros. É estimativa: a parte nascida dos nós é um ajuste.",
    "Rotas sugeridas: em cada mapa só entra o que paga o caminho. Clique no mapa e no botão para criar a rota.",
    "Sem Routes e GatherMate2, os nós vêm da base do site (ForeverNodes) e a rota não é desenhada no jogo.",
    "Inimigos evitados: saem os nós com mais monstros perto, pesados pelo nível (elite vale 3; cinzento, 0).",
    "A coluna do meio das sugestões diz quantos nós a opção dos inimigos tirou; a base é a QuestieDB.",
    "Sessão de farm: anota o que entra nas bolsas e os nós colhidos; vale o menor entre preço e média de 7 dias.",
    "Couros e peixes: chances da base do Classic (CMaNGOS). Peixes não conferidos no Forever; couros, em parte.",
    "Peixes: vale a água do mapa em geral; o número ao lado do mapa é o nível de pesca da área.",
    "Favor: após o preço vem a reputação exigida (de um guia, como as seções do guia). Vendedor aberto vale por cima.",
    "Favor por lucro: lucro de uma fabricação × vendas por dia do item que a receita ensina.",
    "Guia: o que você tem guardado é descontado. Clique num passo para mandar só ele ao Auctionator.",
    "Novidades: o filtro acha uma palavra em qualquer versão."},
  {"Rotas e relevo",
    "As rotas contam o chão em que dá para andar. Ladeira que a montaria sobe (até 50°) é atravessada direto;",
    "parede e penhasco são contornados. Vale para as sugestões, a rota criada no Routes e a ordem dos nós.",
    "Na rota criada no Routes, as linhas do mapa e do minimapa já fazem o contorno. Otimizar pelo Routes desfaz isso.",
    "Vem do relevo do jogo, em células de 7,6 m. Pontes, prédios e cavernas não entram: às vezes o contorno erra.",
    "Lago grande e mar fundo são contornados; rio e água rasa, atravessados. A Stranglekelp tem caminho até a margem.",
    "Nó sem caminho a pé conhecido sai das rotas."},
  {"Bom saber",
    "As caixas no alto de cada tela escolhem o que ver; a dourada é a que está valendo.",
    "Clicar numa linha escolhe o item; os botões do rodapé agem sobre o escolhido.",
    "Clicar no título de uma coluna ordena por ela; de novo, inverte; a terceira vez desfaz.",
    "Caixa \"filtrar por nome\", no alto à direita: mostra só as linhas que têm o texto digitado.",
    "No alto de cada tela vai uma frase curta; com \"(passe o mouse)\" no fim, o mouse mostra o resto.",
    "O botão \"Novidades das versões\", abaixo, mostra o que mudou em cada versão do addon.",
    "Canto de baixo, à direita: arraste para mudar o tamanho da janela; clique direito volta ao normal.",
    "Os preços são da casa de leilões da Horda, ruleset Normal, e as contas são estimativas.",
    "O addon só lê dados: não compra, não anuncia e não envia nada.",
    "Site, com o guia completo: gabrielbadolato.github.io/goblinomics"},
}

local function linhasDaAjuda()
  local linhas = {}
  for _, secao in ipairs(AJUDA) do
    linhas[#linhas + 1] = {titulo = secao[1]}
    for k = 2, #secao do linhas[#linhas + 1] = {esq = secao[k]} end
  end
  return linhas
end

-- O nó do GatherMate2 só traz o nome: o número do item vem dos nomes que o addon conhece.
local idsPorNome
local function idDoNome(procurado)
  if not procurado then return nil end
  if not idsPorNome then
    idsPorNome = {}
    for id, n in pairs(D.nomes or {}) do idsPorNome[n] = id end
    for id, c in pairs(D.cat or {}) do if c[1] then idsPorNome[c[1]] = id end end
  end
  return idsPorNome[procurado]
end

-- O Lua aceita no máximo 200 variáveis locais por arquivo: o que é das rotas vive dentro deste bloco, e só o
-- que as abas usam sai por esta tabela.
local Rotas = {}
do
-- ---- Rotas de coleta (integração opcional com os addons Routes e GatherMate2) ----
-- O Routes guarda cada rota em Routes.db.global.routes[mapa][nome]: route = as paradas (uma coordenada por parada),
-- metadata = os nós de cada parada quando a rota foi agrupada (clusterizada), length = o tamanho em jardas, a unidade
-- do jogo (aqui convertida: na tela vai sempre em metros e quilômetros). A rota não diz que
-- erva é cada nó: isso está no GatherMate2 (gmdbs[tipo][mapa][local] = nó), e as duas coordenadas se casam por
-- Routes:getID(GatherMate2:DecodeLoc(local)), que é como o próprio Routes monta a rota (Plugins/GatherMate2.lua).
-- Sem os dois addons, nada daqui aparece e o resto do Goblinomics segue igual.
-- Unidades por nó, por tipo de coleta. O hotfix de 17/12/2026 dobrou a média das ervas (o minério não mudou).
Rotas.POR_NO = {
  ["Herb Gathering"] = {opcao = "porNoDeErva", padrao = 4, lista = {2, 3, 4, 5, 6}},
  ["Mining"] = {opcao = "porNoDeMinerio", padrao = 2, lista = {1, 1.5, 2, 2.5, 3}}}
-- Ervas que não dobraram: contam metade do ajuste. Demonsage e Marefoil só nascem no Mount Hyjal (o hotfix exclui as de
-- uma zona só); a Stranglekelp entrou pelos dados: de 18 a 20/12 vendeu 1,0x o de antes, como o minério (as outras, 1,3 a 1,6x).
Rotas.SEM_DOBRO = {[248821] = true, [248823] = true, [3820] = true}
-- Desde quando as ervas rendem o dobro (18/12/2026 00:00 UTC): sessão de farm mais antiga não mede o rendimento de hoje.
Rotas.ERVA_DOBRADA_EM = 1797552000
-- Pelo mesmo hotfix, cada nó destas ervas tem de 1% a 3% de chance de dar uma Black Lotus a mais; conta-se o meio.
Rotas.LOTUS, Rotas.CHANCE_DE_LOTUS = 13468, 0.02
Rotas.COM_LOTUS = {[8846] = true, [13463] = true, [13464] = true, [13465] = true, [13466] = true, [13467] = true,
  [248821] = true, [248823] = true}
local METROS_POR_JARDA = 0.9144
-- Nós raros: dão uma unidade só e quase nunca estão nascidos. Contá-los pelo teto distorce a comparação entre
-- rotas (30 nós de Black Lotus valem mais que o resto de uma rota inteira), então ficam fora do ranking e
-- aparecem à parte.
local RAROS = {["Black Lotus"] = true}
-- Para o tempo de uma volta: velocidade a pé de 7 jardas por segundo (6,4 m/s), mais o bônus da montaria; e o
-- tempo gasto em cada nó (desmontar, colher, saquear, montar de novo).
local METROS_POR_SEGUNDO_A_PE = 7 * METROS_POR_JARDA
local SEGUNDOS_POR_NO = 6

-- Distância para a tela, no sistema métrico: "850 m" ou "25,7 km".
local function distancia(metros)
  if metros < 1000 then return numero(math.floor(metros + 0.5)) .. " m" end
  return numero(math.floor(metros / 100 + 0.5) / 10, true) .. " km"
end

local function duracao(segundos)
  local minutos = math.floor(segundos / 60 + 0.5)
  if minutos < 60 then return minutos .. " min" end
  return math.floor(minutos / 60) .. " h " .. string.format("%02d", minutos % 60) .. " min"
end

-- O item que um nó dá. Erva: o nó tem o nome do item. Mineração: o veio dá o minério do metal
-- ("Rich Thorium Vein" → "Thorium Ore"); pedras e gemas que vêm junto não entram na conta.
local function itemDoNo(tipo, nomeDoNo)
  if tipo ~= "Mining" then return idDoNome(nomeDoNo) end
  local metal = nomeDoNo
  for _, prefixo in ipairs({"Ooze Covered ", "Small ", "Rich ", "Poor ", "Heavy ", "Lesser ", "Pure "}) do
    if string.sub(metal, 1, #prefixo) == prefixo then metal = string.sub(metal, #prefixo + 1) end
  end
  for _, sufixo in ipairs({" Mineral Vein", " Vein", " Deposit", " Seam"}) do
    if string.sub(metal, -#sufixo) == sufixo then metal = string.sub(metal, 1, #metal - #sufixo); break end
  end
  return idDoNome(metal .. " Ore") or idDoNome(metal)
end

-- Por quanto se conta uma unidade colhida: o menor entre o anúncio mais barato de agora e a média de 7 dias, já
-- sem a taxa do leilão. Só o anúncio de agora não serve: quando o estoque barato acaba, o menor preço dispara
-- (o Icecap foi de 17s para 69s numa tarde) e a rota inteira parece valer quatro vezes mais do que rende ao vender.
local function valorDaUnidade(id)
  local i = id and D.itens[id]
  if not i or not i.m then return nil end
  local preco = (i.h and i.h < i.m) and i.h or i.m
  return math.floor(preco * (1 - TAXA) + 0.5)
end

-- Os bancos do GatherMate2 que servem a este personagem: ervas se ele tem Herborismo, minérios se tem Mineração.
-- Sem conseguir ler nenhuma das duas do jogo, valem os dois (melhor mostrar a mais do que esconder).
local COLETAS = {{tipo = "Herb Gathering", id = 182, emIngles = "Herbalism", nome = "ervas"},
  {tipo = "Mining", id = 186, emIngles = "Mining", nome = "minérios"}}

local function coletasDoPersonagem()
  local minhas = {}
  for _, c in ipairs(COLETAS) do
    if habilidadeNoJogo(c.id, c.emIngles) then minhas[#minhas + 1] = c end
  end
  if #minhas == 0 then return COLETAS, false end
  return minhas, true
end

-- Unidades por nó do tipo ("Herb Gathering" ou "Mining"). Até a 1.75 era um ajuste só, ervasPorNo, de antes de as
-- ervas dobrarem: ele passa inteiro para o minério e em dobro para a erva.
function Rotas.porNo(tipo, id)
  local r, op = Rotas.POR_NO[tipo] or Rotas.POR_NO["Herb Gathering"], GoblinomicsOpcoes
  if type(op) ~= "table" then op = {} end
  local antigo = tonumber(op.ervasPorNo)
  if antigo and antigo > 0 then
    op.porNoDeErva, op.porNoDeMinerio = op.porNoDeErva or antigo * 2, op.porNoDeMinerio or antigo
  end
  op.ervasPorNo = nil
  local v = tonumber(op[r.opcao])
  return ((v and v > 0) and v or r.padrao) * ((id and Rotas.SEM_DOBRO[id]) and 0.5 or 1)
end

-- O que a chance de uma Black Lotus a mais soma a cada nó colhido deste item (0 nos outros, ou sem preço da Lotus).
function Rotas.lotusPorNo(id)
  if not id or not Rotas.COM_LOTUS[id] then return 0 end
  return (valorDaUnidade(Rotas.LOTUS) or 0) * Rotas.CHANCE_DE_LOTUS
end

function Rotas.avisoDaLotus(dica, valor)
  if valor and valor > 0 then
    dica:AddLine("Inclui " .. moeda(math.floor(valor + 0.5)) .. " por volta pela chance de uma Black Lotus a mais nas ervas de nível alto (1% a 3% por nó; conta 2%).", 0.6, 0.6, 0.6, true)
  end
end

-- Minutos que um nó leva para renascer. Uma volta mais curta que isso não pode ser repetida em seguida: o ouro
-- por hora é contado sobre o maior dos dois tempos. O jogo não informa esse tempo; é um ajuste.
local RENASCIMENTOS = {5, 10, 15, 20, 30}
local function renascimento()
  local v = type(GoblinomicsOpcoes) == "table" and tonumber(GoblinomicsOpcoes.renascimento)
  for _, minutos in ipairs(RENASCIMENTOS) do if v == minutos then return v end end
  return 10
end

-- Que parte dos nós tem erva (ou minério) a cada volta, em %. O GatherMate2 guarda todos os pontos onde o
-- material PODE nascer; no jogo só parte deles está nascida ao mesmo tempo, e há outros jogadores colhendo. Com
-- 100% a conta é o teto teórico. O jogo não informa a fração real: é um ajuste, e o padrão de 50% é um palpite.
local NASCIDOS = {100, 75, 50, 25, 15, 10}
-- Além das opções da lista, vale qualquer valor de 5 a 100: é o que a sessão de farm mede (ver Sessao.medidas).
local function nascidos()
  local v = type(GoblinomicsOpcoes) == "table" and tonumber(GoblinomicsOpcoes.nascidos)
  if v and v >= 5 and v <= 100 then return math.floor(v + 0.5) end
  return 50
end

-- Agrupar: a rota criada pelo relevo não precisa pisar em cada nó. O rastreio do jogo mostra a erva no minimapa de
-- longe (medido no Forever em 06/12/2026: some a 187 jardas, uns 170 m), e só parte dos nós está nascida a cada volta.
-- Com o agrupamento, os nós que se veem de uma parada (a até este tanto de metros EM LINHA RETA, com caminho a pé até
-- ela) ficam fora da volta: a rota liga as paradas, e aos outros nós do grupo só se vai quando a erva aparece. O nó
-- que fica quase no caminho, ou cujo desvio sairia caro, continua sendo parada (Volta.promover). 0 = uma parada por nó.
-- Medido na 1.67 com os nós e o relevo reais de Felwood, Eastern Plaguelands, Swamp of Sorrows e The Hinterlands: contra
-- os 100 m a pé de antes, a volta esperada (com os desvios) ficou 8 a 15% mais curta com 13% dos nós nascidos e 5 a 13%
-- com 25%; com 50% quase nunca compensa agrupar, antes e agora. 125 e 150 m deram o mesmo; 125 deixa mais folga.
Rotas.AGRUPAR = {0, 100, 125, 150}
local function agrupar()
  local v = type(GoblinomicsOpcoes) == "table" and tonumber(GoblinomicsOpcoes.agrupar)
  for _, metros in ipairs(Rotas.AGRUPAR) do if v == metros then return v end end
  return 125
end
Rotas.agrupar = agrupar

-- ---- Coleta de dados (Coleta.lua): o estado, para a linha dos ajustes ----
function Rotas.textoDaColeta()
  if not G.passiva then return CINZA .. "indisponível|r" end
  if not G.passiva.ligada() then return BRANCO .. "desligada|r" end
  local _, _, _, cheia = G.passiva.estado()
  return cheia and (OURO .. "cheia|r") or (VERDE .. "ligada|r")
end
function Rotas.tamanhoDaColeta()
  if not G.passiva then return " (feche e abra o jogo para carregar o arquivo novo)" end
  local trechos, eventos, kb, cheia = G.passiva.estado()
  return " · " .. numero(trechos) .. " trechos de chão, " .. numero(eventos) .. " colheitas e pescarias, uns " .. numero(kb) .. " KB"
    .. (cheia and " · teto atingido: envie o arquivo e apague" or "")
end

-- ---- Anel do rastreio no FarmHud ----
-- Com o addon FarmHud aberto, um anel marca até onde o rastreio do jogo mostra a erva (Rotas.RASTREIO jardas). O FarmHud
-- tem círculos assim, mas o autor os desligou no Forever. Como ele estica o minimapa (lido no FarmHud.lua, SetScales e
-- OnShow): trava o zoom no mínimo e põe o minimapa, redondo, num quadrado de lado FarmHud.size (nas unidades do quadro
-- FarmHud) no centro da tela. A borda desse círculo fica a C_Minimap.GetViewRadius() jardas do personagem; sem essa
-- função vale a medida do Classic no zoom mínimo ao ar livre (BORDA). O anel é só desenho: não recebe cliques.
Rotas.RASTREIO = 187
Rotas.anel = {TRECHOS = 72, BORDA = 233.33, linhas = {}}
G.anel = Rotas.anel
function Rotas.anel.ligado() return not (type(GoblinomicsOpcoes) == "table" and GoblinomicsOpcoes.semAnel == true) end
-- O raio do anel nas unidades do quadro do FarmHud, as jardas do centro à borda do minimapa esticado e o lado dele.
function Rotas.anel.raio()
  local F = _G.FarmHud
  if type(F) ~= "table" then return nil end
  local lado = tonumber(F.size)
  if not lado or lado <= 0 then return nil end
  local visto = C_Minimap and C_Minimap.GetViewRadius and tonumber(C_Minimap.GetViewRadius())
  if not visto or visto <= 0 then visto = Rotas.anel.BORDA end
  return lado / 2 * Rotas.RASTREIO / visto, visto, lado
end
function Rotas.anel.atualizar()
  local A, F = Rotas.anel, _G.FarmHud
  local raio, visto, lado = A.raio()
  -- em lugar fechado o minimapa mostra menos que o alcance do rastreio: o anel cairia fora do desenho
  if not (A.ligado() and raio and raio <= lado / 2) then
    if A.quadro then A.quadro:Hide() end
    A.estado = (not A.ligado() and "desligado") or (not raio and "sem FarmHud") or "fora do minimapa"
    return
  end
  if not A.quadro then
    A.quadro = CreateFrame("Frame", "GoblinomicsAnel", F)
    A.quadro:SetPoint("CENTER", F, "CENTER", 0, 0)
    A.quadro:SetSize(2, 2)
    A.quadro:EnableMouse(false)
    A.quadro:SetFrameLevel(10)
  end
  raio = math.floor(raio * 2 + 0.5) / 2
  if A.desenhado ~= raio and A.quadro.CreateLine then
    for k = 1, A.TRECHOS do
      local linha = A.linhas[k] or A.quadro:CreateLine(nil, "OVERLAY")
      if not linha then break end
      A.linhas[k] = linha
      local de, ate = (k - 1) / A.TRECHOS * 2 * math.pi, k / A.TRECHOS * 2 * math.pi
      linha:SetColorTexture(1, 0.82, 0, 0.55)
      linha:SetThickness(2)
      linha:SetStartPoint("CENTER", A.quadro, raio * math.cos(de), raio * math.sin(de))
      linha:SetEndPoint("CENTER", A.quadro, raio * math.cos(ate), raio * math.sin(ate))
    end
    A.desenhado = raio
  end
  A.quadro:Show()
  A.estado = "anel a " .. math.floor(raio / (lado / 2) * 100 + 0.5) .. "% da borda"
end
do
  local relogio, passou = CreateFrame("Frame"), 0
  relogio:SetScript("OnUpdate", function(_, dt)
    passou = passou + (tonumber(dt) or 0)
    if passou < 0.5 then return end
    passou = 0
    local F = _G.FarmHud
    if type(F) == "table" and type(F.IsShown) == "function" and F:IsShown() then pcall(Rotas.anel.atualizar) end
  end)
end

-- Bônus de velocidade da montaria, em %: 100 (épica) ou 60.
local function montaria()
  local v = type(GoblinomicsOpcoes) == "table" and tonumber(GoblinomicsOpcoes.montaria)
  return v == 60 and 60 or 100
end

-- A cada nó novo que o GatherMate2 grava, o Routes o encaixa sozinho nas rotas do mapa cuja lista de materiais
-- (selection) tem aquele nó (Routes:InsertNode). Na rota agrupada ele junta o nó ao ponto vizinho e move esse ponto
-- para o meio dos dois (tryInsert, no TSP.lua); na rota do relevo o vizinho pode ser uma dobra de contorno ou uma
-- parada, e a linha entorta um pouco a cada erva colhida fora do lugar previsto. Com a lista vazia o Routes não
-- mexe na rota; a lista de verdade fica em gobSelecao. O nó novo entra quando a rota é recriada pelo botão.
function Rotas.proteger(rota)
  if type(rota.selection) == "table" and next(rota.selection) then
    rota.gobSelecao, rota.selection = rota.selection, {}
  end
end

-- Os dois addons estão carregados e têm o que esta leitura usa?
local function rotasDisponiveis()
  local R, GM = _G.Routes, _G.GatherMate2
  return type(R) == "table" and type(GM) == "table" and type(R.db) == "table" and type(R.db.global) == "table"
    and type(R.db.global.routes) == "table" and type(R.getID) == "function"
    and type(GM.gmdbs) == "table" and type(GM.DecodeLoc) == "function" and type(GM.GetNameForNode) == "function"
end
G.rotasDisponiveis = rotasDisponiveis

-- Coordenada do Routes → {tipo de banco do GatherMate2, nó}, para um mapa.
local function nosDoMapa(R, GM, mapa)
  local indice = {}
  for tipo, banco in pairs(GM.gmdbs) do
    local doMapa = banco[mapa]
    if type(doMapa) == "table" then
      for onde, no in pairs(doMapa) do
        if type(onde) == "number" then
          local x, y = GM:DecodeLoc(onde)
          indice[R:getID(x, y)] = {tipo, no}
        end
      end
    end
  end
  return indice
end

-- Uma entrada por rota salva: nós reais por material (não as paradas), valor de uma volta sem os raros, os raros
-- à parte, distância, tempo estimado e ouro por hora. Ordenadas pelo ouro por hora.
local function rotasDoRoutes()
  if not rotasDisponiveis() then return nil end
  local R, GM = _G.Routes, _G.GatherMate2
  local velocidade, saida = METROS_POR_SEGUNDO_A_PE * (1 + montaria() / 100), {}
  for mapa, rotas in pairs(R.db.global.routes) do
    local indice
    for nomeDaRota, r in pairs(type(rotas) == "table" and rotas or {}) do
      -- a rota do campeonato de pesca não é de coleta: não entra na conta de ouro por hora
      if type(r) == "table" and type(r.route) == "table" and #r.route > 0 and not r.gobPesca then
        indice = indice or nosDoMapa(R, GM, mapa)
        local contagem, tipoDoNo, nos, semDado = {}, {}, 0, 0
        -- pontos de passagem do contorno (rota criada pelo relevo) não são nós: só fazem a linha dar a volta
        local passagens = type(r.gobPassagens) == "table" and r.gobPassagens or {}
        -- rota criada pelo relevo antes da 1.68: tira a lista de materiais para o Routes não mexer nela (ver Rotas.proteger)
        if type(r.gobPassagens) == "table" then Rotas.proteger(r) end
        local function contar(coordenada)
          if passagens[coordenada] then return end
          nos = nos + 1
          local achado = indice[coordenada]
          local nomeDoNo = achado and GM:GetNameForNode(achado[1], achado[2])
          if nomeDoNo then contagem[nomeDoNo] = (contagem[nomeDoNo] or 0) + 1; tipoDoNo[nomeDoNo] = achado[1] else semDado = semDado + 1 end
        end
        if type(r.metadata) == "table" then
          for _, parada in ipairs(r.metadata) do
            for _, coordenada in ipairs(parada) do contar(coordenada) end
          end
        else
          for _, coordenada in ipairs(r.route) do contar(coordenada) end
        end
        local materiais, valor, valorRaro, nosRaros, semPreco, deLotus = {}, 0, 0, 0, 0, 0
        for nomeDoNo, quantos in pairs(contagem) do
          local id = itemDoNo(tipoDoNo[nomeDoNo], nomeDoNo)
          local unidade = valorDaUnidade(id)
          local raro = RAROS[nomeDoNo] or false
          -- o raro fica pelo teto (aparece à parte); o resto conta só a fração dos nós que se supõe nascida
          local rende, parte = raro and 1 or Rotas.porNo(tipoDoNo[nomeDoNo], id), raro and 1 or nascidos() / 100
          local total = unidade and (unidade * rende + Rotas.lotusPorNo(id)) * quantos * parte or nil
          if total then deLotus = deLotus + Rotas.lotusPorNo(id) * quantos * parte end
          if not total then semPreco = semPreco + quantos
          elseif raro then valorRaro, nosRaros = valorRaro + total, nosRaros + quantos
          else valor = valor + total end
          materiais[#materiais + 1] = {nome = nomeDoNo, id = id, nos = quantos, unidade = unidade, rende = rende, parte = parte, total = total, raro = raro}
        end
        table.sort(materiais, function(a, b)
          if a.raro ~= b.raro then return b.raro end
          if (a.total or -1) ~= (b.total or -1) then return (a.total or -1) > (b.total or -1) end
          return a.nome < b.nome
        end)
        local okZona, zona = pcall(R.GetZoneName, mapa)
        local metros = (tonumber(r.length) or 0) * METROS_POR_JARDA
        local segundos = metros / velocidade + nos * (nascidos() / 100) * SEGUNDOS_POR_NO
        saida[#saida + 1] = {nome = tostring(nomeDaRota), zona = (okZona and zona) or ("mapa " .. tostring(mapa)), nos = nos, paradas = next(passagens) and (tonumber(r.gobParadas) or nos) or #r.route,
          metros = metros, agrupada = type(r.metadata) == "table", materiais = materiais, valor = valor,
          valorRaro = valorRaro, nosRaros = nosRaros, deLotus = deLotus, semDado = semDado, semPreco = semPreco, segundos = segundos,
          ciclo = math.max(segundos, renascimento() * 60),
          porHora = segundos > 0 and valor / math.max(segundos, renascimento() * 60) * 3600 or 0, porKm = metros > 0 and valor / (metros / 1000) or 0}
      end
    end
  end
  table.sort(saida, function(a, b)
    if a.porHora ~= b.porHora then return a.porHora > b.porHora end
    return a.nome < b.nome
  end)
  return saida
end
G.rotasDoRoutes = rotasDoRoutes

-- Evitar inimigos nas sugestões de rota: não, um pouco (20% dos nós) ou bastante (40%). Ver mais abaixo.
-- A volta: a ordem de visita, o relevo e o agrupamento das rotas (as funções ficam mais abaixo, depois das sugestões).
local Volta = {}

local EVITAR = {{fracao = 0, nome = "não"}, {fracao = 0.2, nome = "um pouco"}, {fracao = 0.4, nome = "bastante"}}
local function evitarInimigos()
  local v = type(GoblinomicsOpcoes) == "table" and tonumber(GoblinomicsOpcoes.evitarInimigos)
  return EVITAR[v or 1] or EVITAR[1], (EVITAR[v or 1] and v) or 1
end

-- O estado dos ajustes, em uma frase, para abrir a linha de explicação: o que está valendo fica à vista na
-- própria tela, e não só no rótulo de um botão.
local function resumoDosAjustes(comInimigos)
  local partes = {}
  if comInimigos then
    local evitar = evitarInimigos()
    partes[#partes + 1] = evitar.fracao > 0 and (VERDE .. "evita inimigos: " .. evitar.nome .. "|r") or (BRANCO .. "não evita inimigos|r")
  end
  partes[#partes + 1] = agrupar() > 0 and ("grupos de " .. B(agrupar() .. " m")) or B("sem agrupar")
  partes[#partes + 1] = B(nascidos() .. "%") .. " nascidos"
  local tipos = coletasDoPersonagem()
  partes[#partes + 1] = (#tipos == 1 and B(numero(Rotas.porNo(tipos[1].tipo), true))
    or (B(numero(Rotas.porNo("Herb Gathering"), true)) .. " erva e " .. B(numero(Rotas.porNo("Mining"), true)) .. " minério")) .. "/nó"
  -- a montaria quase nunca muda: nas sugestões, onde a linha é mais longa, fica só na tela de ajustes
  if not comInimigos then partes[#partes + 1] = "montaria " .. B(montaria() .. "%") end
  partes[#partes + 1] = "renasce " .. B(renascimento() .. " min")
  return table.concat(partes, " · ") .. "."
end

-- A tela de ajustes: uma linha por opção, com o valor de agora e, ao lado, todas as opções, a de agora realçada.
-- Clicar na linha passa à opção seguinte.
local function linhasDosAjustes()
  local function proximo(lista, atual)
    for k, v in ipairs(lista) do if v == atual then return lista[k % #lista + 1] end end
    return lista[1]
  end
  -- "não · [um pouco] · bastante": todas as opções, a escolhida em dourado e entre colchetes
  local function asOpcoes(nomes, escolhida)
    local partes = {}
    for k, n in ipairs(nomes) do
      partes[k] = (k == escolhida) and (OURO .. "[" .. n .. "]|r") or (CINZA .. n .. "|r")
    end
    return table.concat(partes, CINZA .. " · |r")
  end
  local function posicao(lista, valor)
    for k, v in ipairs(lista) do if v == valor then return k end end
    return 1
  end
  local function nomesDe(lista, sufixo)
    local nomes = {}
    for k, v in ipairs(lista) do nomes[k] = numero(v, v ~= math.floor(v) or sufixo == "") .. (sufixo == "'" and "" or sufixo) end
    return nomes
  end
  -- as opções da lista e, quando o valor de agora não é nenhuma delas (veio da sessão de farm), ele no fim, realçado
  local function comOMedido(lista, sufixo, atual)
    local nomes, qual = nomesDe(lista, sufixo), nil
    for k, v in ipairs(lista) do if v == atual then qual = k end end
    if not qual then
      nomes[#nomes + 1] = numero(atual, atual ~= math.floor(atual)) .. sufixo .. " medido"
      qual = #nomes
    end
    return asOpcoes(nomes, qual)
  end
  local medido = (G.sessao and G.sessao.medidas and G.sessao.medidas()) or {}
  local podeAplicar = (medido.ervasPorNo or medido.nascidos) and true or false
  local partesDoMedido = {}
  if medido.ervasPorNo then partesDoMedido[#partesDoMedido + 1] = numero(math.floor(medido.ervasPorNo * 10 + 0.5) / 10, true) .. "/nó" end
  if medido.nascidos then partesDoMedido[#partesDoMedido + 1] = math.floor(medido.nascidos + 0.5) .. "%" end
  local medidoEmTexto = podeAplicar and (BRANCO .. table.concat(partesDoMedido, " · ") .. "|r") or (CINZA .. "nada medido|r")
  local evitar, qualEvitar = evitarInimigos()
  -- a explicação de cada ajuste aparece ao passar o mouse na linha dele
  local function explica(titulo, ...)
    local textos = {...}
    return function(dica)
      dica:AddLine(titulo)
      for _, t in ipairs(textos) do dica:AddLine(t, 1, 1, 1, true) end
    end
  end
  local linhas = {
    {titulo = "Rotas  ·  clique numa linha para passar à opção seguinte"},
    {escolhivel = true, esq = "Evitar inimigos", meio = evitar.fracao > 0 and (VERDE .. "sim, " .. evitar.nome .. "|r") or (BRANCO .. "não|r"),
      dir = asOpcoes({"não", "um pouco", "bastante"}, qualEvitar),
      aoClicar = function() GoblinomicsOpcoes.evitarInimigos = qualEvitar % #EVITAR + 1 end,
      dica = explica("Evitar inimigos", "Só nas rotas sugeridas. \"Um pouco\" tira os 20% dos nós com mais monstros; \"bastante\", 40%.", "O caminho entre os nós desvia das áreas cheias deles quando há outro jeito (na rota criada no Routes).", "Cada monstro pesa pelo nível dele contra o seu: mais forte pesa mais, elite vale 3, cinzento não conta.")},
    {escolhivel = true, esq = "Agrupar nós próximos", meio = agrupar() > 0 and (VERDE .. "sim, até " .. agrupar() .. " m|r") or (BRANCO .. "não|r"),
      dir = asOpcoes({"não", "100 m", "125 m", "150 m"}, posicao(Rotas.AGRUPAR, agrupar())),
      aoClicar = function() GoblinomicsOpcoes.agrupar = proximo(Rotas.AGRUPAR, agrupar()) end,
      dica = explica("Agrupar nós próximos", "O rastreio mostra a erva no minimapa a uns 170 m.", "Nó que se vê de uma parada, em linha reta e até a distância do ajuste, fica fora da volta: você só desvia quando a erva aparece.", "Nó quase no caminho segue como parada.")},
    {escolhivel = true, esq = "Nós nascidos por volta", meio = BRANCO .. nascidos() .. "%|r",
      dir = comOMedido(NASCIDOS, "%", nascidos()),
      aoClicar = function() GoblinomicsOpcoes.nascidos = proximo(NASCIDOS, nascidos()) end,
      dica = explica("Nós nascidos por volta", "O GatherMate2 guarda onde o material pode nascer; só parte tem erva a cada volta.", "Com 100% a conta é o teto. O padrão de 50% é um palpite: ajuste pelo que você vê colhendo, ou use o medido nas sessões de farm.")},
    {escolhivel = true, esq = "Usar o medido nas sessões de farm", meio = medidoEmTexto,
      dir = podeAplicar and (CINZA .. "clique: aplica nos ajustes acima|r") or (CINZA .. "sem medida: faça uma sessão de farm|r"),
      aoClicar = function()
        if medido.ervasPorNo then GoblinomicsOpcoes.porNoDeErva = math.floor(medido.ervasPorNo * 10 + 0.5) / 10 end
        if medido.nascidos then GoblinomicsOpcoes.nascidos = math.floor(medido.nascidos + 0.5) end
      end,
      dica = explica("Usar o medido nas sessões de farm", "Põe nos ajustes acima as unidades por nó de erva e a fração de nós nascidos que as suas sessões de farm mediram.", "As unidades vêm só das sessões desde 18/12, quando a erva por nó dobrou.", "A fração sai do tempo que você levou por nó contra a volta prevista no mapa: já inclui luta, concorrência e desvio.")},
    {escolhivel = true, esq = "Montaria", meio = BRANCO .. montaria() .. "%|r",
      dir = asOpcoes({"60%", "100%"}, montaria() == 100 and 2 or 1),
      aoClicar = function() GoblinomicsOpcoes.montaria = montaria() == 100 and 60 or 100 end,
      dica = explica("Montaria", "Velocidade usada no tempo da volta. 100% é a épica (12,8 m/s); 60%, a comum (10,2 m/s).")},
    {escolhivel = true, esq = "Renascimento dos nós", meio = BRANCO .. renascimento() .. " min|r",
      dir = asOpcoes(nomesDe(RENASCIMENTOS, "'"), posicao(RENASCIMENTOS, renascimento())) .. CINZA .. " (min)|r",
      aoClicar = function() GoblinomicsOpcoes.renascimento = proximo(RENASCIMENTOS, renascimento()) end,
      dica = explica("Renascimento dos nós", "O jogo não informa. Com 10 min, uma volta de 6 min conta como uma a cada 10.")},
    {titulo = "Pesca e FarmHud"},
    {escolhivel = true, esq = "Criar a rota do campeonato de pesca",
      meio = (Rotas.rotaDePesca and Rotas.rotaDePesca()) and (VERDE .. "já está no Routes|r") or (_G.Routes and (BRANCO .. "ainda não criada|r") or (CINZA .. "precisa do addon Routes|r")),
      dir = CINZA .. "clique: cria a rota dos " .. (#Rotas.CARDUMES / 2) .. " cardumes|r",
      aoClicar = function()
        local _, aviso = Rotas.criarRotaDePesca()
        dizer(aviso)
      end,
      dica = explica("Criar a rota do campeonato de pesca", "Os pontos onde o cardume de Tastyfish pode nascer, pela base do Classic (não conferida no Forever).", "Precisa do addon Routes.")},
    {escolhivel = true, esq = "Anel do rastreio no FarmHud", meio = Rotas.anel.ligado() and (VERDE .. "ligado|r") or (BRANCO .. "desligado|r"),
      dir = asOpcoes({"desligado", "ligado"}, Rotas.anel.ligado() and 2 or 1) .. CINZA .. (function()
        local raio, visto, lado = Rotas.anel.raio()
        if not raio then return " (precisa do FarmHud; abra-o uma vez)" end
        return " · anel a " .. math.floor(raio / (lado / 2) * 100 + 0.5) .. "% da borda, que fica a " .. distancia(visto * METROS_POR_JARDA)
      end)() .. "|r",
      aoClicar = function() GoblinomicsOpcoes.semAnel = Rotas.anel.ligado() and true or nil; pcall(Rotas.anel.atualizar) end,
      dica = explica("Anel do rastreio no FarmHud", "Com o FarmHud aberto, um anel dourado marca até onde o rastreio mostra a erva (uns 170 m).", "Erva nascida aparece quando cruza o anel. Em lugar fechado o minimapa mostra menos que isso e o anel some.", "O FarmHud também mostra as linhas do Routes e os nós do GatherMate2 em volta do personagem.")},
    {titulo = "Coleta de dados"},
    {escolhivel = true, esq = "Coleta de dados (caminho, colheitas, peixes)", meio = Rotas.textoDaColeta(),
      dir = asOpcoes({"desligada", "ligada"}, (G.passiva and G.passiva.ligada()) and 2 or 1) .. CINZA .. Rotas.tamanhoDaColeta() .. "|r",
      aoClicar = function() if G.passiva then G.passiva.alternar() end end,
      dica = explica("Coleta de dados", "Ligada, o addon anota por onde você anda e o que cada colheita e cada pescaria rende.", "Fica só no arquivo de dados salvos do addon, no seu PC; nada é enviado. Serve para corrigir o relevo das rotas.", "Cada trecho de chão (7,6 m) é guardado uma vez só, até 120.000 trechos; voando, morto, parado ou em masmorra, nada.")},
    {escolhivel = true, esq = "Apagar os dados coletados", meio = (G.passiva and G.passiva.pedindoConfirmacao()) and (OURO .. "confirma?|r") or (CINZA .. "-|r"),
      dir = (G.passiva and G.passiva.pedindoConfirmacao()) and (OURO .. "clique de novo em até 10 s para apagar tudo|r")
        or (CINZA .. "depois de me enviar o arquivo de dados salvos; pede dois cliques|r"),
      aoClicar = function() if G.passiva and G.passiva.esvaziar() then dizer("dados coletados apagados.") end end,
      dica = explica("Apagar os dados coletados", "Esvazia o caminho, as colheitas e as pescarias guardados. Pede dois cliques em até 10 segundos.", "Use depois de enviar o arquivo de dados salvos ao desenvolvedor.")},
  }
  -- uma linha de unidades por nó para cada coleta do personagem, logo depois dos nós nascidos
  for k, c in ipairs((coletasDoPersonagem())) do
    local r, agoraVale, deErva = Rotas.POR_NO[c.tipo], Rotas.porNo(c.tipo), c.tipo == "Herb Gathering"
    local rotulo = "Unidades por nó de " .. (deErva and "erva" or "minério")
    table.insert(linhas, 4 + k, {escolhivel = true, esq = rotulo, meio = BRANCO .. numero(agoraVale, true) .. "|r",
      dir = comOMedido(r.lista, "", agoraVale), aoClicar = function() GoblinomicsOpcoes[r.opcao] = proximo(r.lista, agoraVale) end,
      dica = deErva and explica(rotulo, "O hotfix de 17/12/2026 dobrou a média de ervas por nó; o jogo não diz o número. O padrão, 4, é o dobro da média do Classic.",
          "Demonsage, Marefoil e Stranglekelp contam metade: pelos dados do leilão, elas não dobraram.",
          "Black Lotus conta sempre 1. Gromsblood, Dreamfoil, Golden Sansam, Mountain Silversage, Plaguebloom, Icecap, Demonsage e Marefoil somam 2% do valor de uma Black Lotus por nó.")
        or explica(rotulo, "O jogo não informa; 2 é a média do Classic. O hotfix que dobrou as ervas não mexeu no minério.")})
  end
  return "Ajustes\nClique numa linha para trocar a opção. Passe o mouse para ver o que cada uma faz.", linhas
end

local function linhasDasRotas()
  local rotas = rotasDoRoutes()
  if not rotas then
    return "Rotas\nPrecisa dos addons Routes e GatherMate2 carregados; o resto do Goblinomics funciona igual.", {}
  end
  if #rotas == 0 then
    return "Rotas  ·  nenhuma rota salva\nCrie uma rota no addon Routes (com os nós do GatherMate2) e ela aparece aqui com o valor estimado.", {}
  end
  local linhas = {}
  for posicao, r in ipairs(rotas) do
    linhas[#linhas + 1] = {k = {r.nome, r.valor, r.porHora},
      esq = CINZA .. posicao .. ". |r" .. BRANCO .. r.nome .. "|r" .. CINZA .. " · " .. r.zona .. "|r",
      meio = r.valor > 0 and redonda(r.valor) or (CINZA .. "sem preço|r"),
      dir = BRANCO .. redonda(r.porHora) .. "|r" .. CINZA .. "/h · " .. distancia(r.metros) .. " · " .. duracao(r.segundos) .. "|r",
      dica = function(dica)
        dica:AddLine(r.nome .. " · " .. r.zona)
        dica:AddLine(r.nos .. " nós em " .. r.paradas .. " paradas · " .. distancia(r.metros) .. " · cerca de " .. duracao(r.segundos), 1, 1, 1, true)
        dica:AddLine(" ")
        dica:AddLine(nascidos() == 100 and "Uma volta, se todo nó estivesse nascido (teto):" or ("Uma volta, com " .. nascidos() .. "% dos nós nascidos:"), 0.78, 0.78, 0.78, true)
        for _, m in ipairs(r.materiais) do
          if not m.raro then
            dica:AddDoubleLine(m.nos .. " nós de " .. m.nome .. CINZA .. (m.parte < 1 and (" × " .. math.floor(m.parte * 100 + 0.5) .. "%") or "") .. " × " .. numero(m.rende, true)
              .. (m.unidade and (" × " .. moeda(m.unidade)) or "") .. "|r", m.total and moeda(m.total) or (CINZA .. "sem preço|r"), 1, 1, 1, 1, 1, 1)
          end
        end
        dica:AddDoubleLine(OURO .. "Total sem raros|r", OURO .. moeda(r.valor) .. "|r")
        Rotas.avisoDaLotus(dica, r.deLotus)
        dica:AddDoubleLine("Por hora", moeda(r.porHora), 1, 1, 1, 1, 1, 1)
        if r.ciclo > r.segundos + 1 then
          dica:AddLine("A volta leva menos que os " .. renascimento() .. " min de renascimento: a conta por hora supõe uma volta a cada " .. renascimento() .. " min.", 1, 0.82, 0, true)
        end
        dica:AddDoubleLine("Por quilômetro", moeda(r.porKm), 1, 1, 1, 1, 1, 1)
        if r.nosRaros > 0 then
          dica:AddLine(" ")
          dica:AddLine("Raros, fora do ranking (quase nunca estão nascidos):", 0.78, 0.78, 0.78, true)
          for _, m in ipairs(r.materiais) do
            if m.raro then
              dica:AddDoubleLine(m.nos .. " nós de " .. m.nome .. CINZA .. (m.unidade and (" × " .. moeda(m.unidade)) or "") .. "|r",
                m.total and moeda(m.total) or (CINZA .. "sem preço|r"), 1, 1, 1, 1, 1, 1)
            end
          end
        end
        dica:AddLine(" ")
        if r.semDado > 0 then dica:AddLine(r.semDado .. " nós da rota não estão mais no GatherMate2 e ficaram de fora.", 1, 0.4, 0.4, true) end
        if r.semPreco > 0 then dica:AddLine(r.semPreco .. " nós são de material sem preço no leilão agora.", 0.78, 0.78, 0.78, true) end
        dica:AddLine(r.agrupada and "Rota agrupada: a conta usa os nós reais, não as paradas." or "Rota sem agrupamento: cada parada é um nó.", 0.6, 0.6, 0.6, true)
        dica:AddLine("Tempo: montaria de " .. montaria() .. "% em linha reta entre as paradas, mais " .. SEGUNDOS_POR_NO .. " s por nó colhido. Por terra, com desvios, leva mais.", 0.6, 0.6, 0.6, true)
        dica:AddLine("Preço: o menor entre o anúncio de agora e a média de 7 dias, sem a taxa de 5%. A fração de nós nascidos é um ajuste (botão \"Ajustes das rotas\"); o jogo não a informa.", 0.6, 0.6, 0.6, true)
      end}
  end
  local melhor = rotas[1]
  return B(#rotas) .. (#rotas == 1 and " rota" or " rotas") .. "  ·  melhor agora: " .. B(melhor.nome) .. "  ·  " .. B(redonda(melhor.porHora)) .. " por hora"
    .. "\n" .. resumoDosAjustes(false), linhas
end

-- ---- Rotas sugeridas: o que colher em cada mapa, pelos preços de agora ----
-- Para cada mapa com nós no GatherMate2 (das profissões de coleta do personagem), os materiais entram do mais
-- valioso por nó para o menos, e fica a combinação que dá mais ouro por hora: um material barato só entra se o
-- valor dele pagar o caminho a mais. O tamanho do caminho é estimado pelo "vizinho mais próximo" (sempre ao nó
-- mais perto ainda não visitado), encurtado por um fator medido contra quatro rotas reais já agrupadas e
-- otimizadas pelo Routes (real ÷ estimado entre 0,64 e 0,80). A rota de verdade quem faz é o Routes, pelo botão.
-- Nos mapas com relevo a rota é a do addon: agrupada (ver `agrupar`), a simulação com os nós e o relevo reais de
-- Swamp of Sorrows, Felwood e Eastern Plaguelands deu 0,63 a 0,71 já com os desvios até as ervas nascidas, e o 0,68
-- continua valendo; sem agrupar, a volta nó a nó deu 0,72 a 0,85 (Rotas.FATOR_SEM_AGRUPAR).
-- Com o relevo do mapa (Relevo.lua), o caminho ainda é alongado pelo fator do mapa (quanto o terreno obriga a
-- contornar, entre nós vizinhos) e os nós sem chão andável por perto ficam de fora.
-- Em 11/12/2026 (1.73) a razão foi medida de novo, já com o agrupamento pelo raio de visão da 1.67, nos 12 mapas
-- com relevo que dão sugestão de ervas (nós do ForeverNodes): a volta agrupada mais os desvios esperados, dividida
-- pelo vizinho mais próximo vezes o fator do relevo. Ela depende do ajuste de nós nascidos, porque os desvios
-- crescem com ele: mediana 0,62 com 10%, 0,64 com 15%, 0,70 com 25% e 0,76 com 50% (entre mapas, 0,1 para cada
-- lado). Com 100% a rota não fica agrupada, e vale o fator sem agrupar. Entre os pontos medidos, a reta.
local FATOR_POR_NASCIDOS = {{10, 0.62}, {15, 0.64}, {25, 0.70}, {50, 0.76}, {100, 0.78}}
local function fatorDoCaminho()
  local n = nascidos()
  local antes = FATOR_POR_NASCIDOS[1]
  if n <= antes[1] then return antes[2] end
  for k = 2, #FATOR_POR_NASCIDOS do
    local p = FATOR_POR_NASCIDOS[k]
    if n <= p[1] then return antes[2] + (p[2] - antes[2]) * (n - antes[1]) / (p[1] - antes[1]) end
    antes = p
  end
  return antes[2]
end
Rotas.fatorDoCaminho = fatorDoCaminho
Rotas.FATOR_SEM_AGRUPAR = 0.78
local MINIMO_DE_NOS = 15
local SUGESTOES_NA_TELA = 12
local PREFIXO_DA_ROTA = "Gob: "
local sugestoesGuardadas, assinaturaDasSugestoes

-- Inimigos: D.perigo[mapa] traz, por nível do monstro (mais 100 se elite), quantos monstros hostis à Horda nascem em
-- cada célula de uma grade de 36 x 36 do mapa (QuestieDB; ver ferramentas/questie_inimigos.py para o formato e os limites). Com a
-- opção ligada, cada mapa perde a fração dos nós com mais monstros por perto, e essas células viram áreas que o
-- caminho do Routes evita cruzar. É relativo ao mapa: erva nasce onde há monstro, então um limite fixo tiraria
-- quase tudo em alguns mapas e nada em outros.
local LADO_DA_GRADE = 36
-- Quanto um monstro pesa para o personagem (1 = um monstro comum do nível dele). Para quem colhe montado, o que
-- atrapalha é o monstro agredir e derrubar da montaria, e isso o de nível um pouco mais baixo faz quase igual: o
-- desconto pelo nível é pequeno (8% por nível, de 0,6 ao dobro; até a 1.62 um monstro 9 níveis abaixo valia um
-- quarto, e Jaedenar, em Felwood, passava por área tranquila). O elite valer 3 é estimativa. Monstro cinzento,
-- que já não dá experiência, não conta.
local function pesoDoInimigo(codigo, nivel)
  local doMonstro = codigo % 100
  local cinza = (nivel <= 5 and 0) or (nivel <= 39 and nivel - 5 - math.floor(nivel / 10)) or (nivel - 1 - math.floor(nivel / 5))
  if doMonstro <= cinza then return 0 end
  local d = doMonstro - nivel
  return math.min(2, math.max(0.6, 1 + 0.08 * d)) * (codigo >= 100 and 3 or 1)
end
Rotas.CERCADO = 3              -- com tantas células cheias em volta (de oito), o nó conta como cercado
local PERIGO_MINIMO = 3        -- abaixo disso por perto, o nó fica mesmo com a opção ligada
local AREAS_PROIBIDAS = 25     -- quantas células, das mais cheias, o caminho deve contornar
local gradesDeInimigos = {}

-- {célula = monstros} do mapa, cada monstro com o peso do nível dele contra o do personagem.
local function gradeDeInimigos(mapa)
  local nivel = (UnitLevel and tonumber(UnitLevel("player"))) or 60
  local chave = mapa .. ":" .. nivel
  if gradesDeInimigos[chave] ~= nil then return gradesDeInimigos[chave] end
  local niveis, grade = D.perigo and D.perigo[mapa], false
  if type(niveis) == "table" then
    grade = {}
    for codigo, texto in pairs(niveis) do
      local peso = (type(codigo) == "number" and type(texto) == "string") and pesoDoInimigo(codigo, nivel) or 0
      if peso > 0 then
        for i = 1, #texto - 2, 3 do
          local celula = tonumber(string.sub(texto, i, i + 1), 36)
          local quantos = tonumber(string.sub(texto, i + 2, i + 2), 36)
          if celula and quantos then grade[celula] = (grade[celula] or 0) + quantos * peso end
        end
      end
    end
  end
  gradesDeInimigos[chave] = grade
  return grade
end

-- Monstros por perto de um ponto (x, y em fração do mapa): os da célula, mais um quarto dos das oito vizinhas.
local function perigoEm(grade, x, y)
  local coluna, linha = math.min(LADO_DA_GRADE - 1, math.floor(x * LADO_DA_GRADE)), math.min(LADO_DA_GRADE - 1, math.floor(y * LADO_DA_GRADE))
  local perto = grade[linha * LADO_DA_GRADE + coluna] or 0
  for dl = -1, 1 do
    for dc = -1, 1 do
      local l, c = linha + dl, coluna + dc
      if (dl ~= 0 or dc ~= 0) and l >= 0 and l < LADO_DA_GRADE and c >= 0 and c < LADO_DA_GRADE then
        perto = perto + 0.25 * (grade[l * LADO_DA_GRADE + c] or 0)
      end
    end
  end
  return perto, linha * LADO_DA_GRADE + coluna
end

-- De onde vêm os nós e o tamanho dos mapas: do Routes e do GatherMate2 do jogador, quando ele os tem; senão, dos
-- dados do addon (D.nos e D.mapas, os mesmos nós do site: base ForeverNodes, registros de jogadores no Forever).
-- Nesse caso devolve dois objetos com só o que as sugestões usam dos dois addons. O terceiro valor diz se é a base.
local daBase
local function fontesDosNos()
  local R = _G.Routes
  if rotasDisponiveis() and type(R.Dragons) == "table" and type(R.Dragons.GetZoneSize) == "function" then return R, _G.GatherMate2, false end
  if type(D.nos) ~= "table" or type(D.mapas) ~= "table" then return nil end
  if not daBase then
    local GM = {gmdbs = {["Herb Gathering"] = {}, ["Mining"] = {}}, nomes = {}}
    for k, no in ipairs(D.nos) do
      GM.nomes[k] = no.n
      local banco = GM.gmdbs[no.t == 186 and "Mining" or "Herb Gathering"]
      for mapa, texto in pairs(type(no.p) == "table" and no.p or {}) do
        if type(texto) == "string" then
          banco[mapa] = banco[mapa] or {}
          for i = 1, #texto - 3, 4 do
            local x, y = tonumber(string.sub(texto, i, i + 1), 36), tonumber(string.sub(texto, i + 2, i + 3), 36)
            if x and y then banco[mapa][x * 1296 + y] = k end
          end
        end
      end
    end
    function GM:GetNameForNode(_, no) return self.nomes[no] end
    function GM:DecodeLoc(onde) return math.floor(onde / 1296) / 1000, (onde % 1296) / 1000 end
    local R2 = {Dragons = {}}
    function R2.Dragons:GetZoneSize(mapa)
      local m = D.mapas[mapa]
      if type(m) == "table" then return m[1], m[2] end
    end
    function R2:getID(x, y) return math.floor(x * 10000) * 10000 + math.floor(y * 10000) end
    function R2.GetZoneName(mapa) return type(D.mapas[mapa]) == "table" and D.mapas[mapa][3] or nil end
    daBase = {R2, GM}
  end
  return daBase[1], daBase[2], true
end

local function sugestoesDisponiveis()
  return fontesDosNos() ~= nil
end
G.sugestoesDisponiveis = sugestoesDisponiveis

-- Os mapas que têm nós de um tipo. O GatherMate2 reparte o banco em armazenamentos; num banco simples, é a própria tabela.
local function mapasComNos(GM, tipos)
  local mapas, vistos = {}, {}
  local function juntar(tabela)
    for mapa, nos in pairs(type(tabela) == "table" and tabela or {}) do
      if type(mapa) == "number" and type(nos) == "table" and not vistos[mapa] then
        vistos[mapa] = true
        mapas[#mapas + 1] = mapa
      end
    end
  end
  for _, c in ipairs(tipos) do
    local banco = GM.gmdbs[c.tipo]
    if type(banco) == "table" then
      juntar(rawget(banco, "__gm2_base_storage"))
      for _, armazenamento in pairs(rawget(banco, "__gm2_storage_map") or {}) do juntar(armazenamento) end
      juntar(banco)
    end
  end
  table.sort(mapas)
  return mapas
end

-- Tamanho, em jardas, do caminho fechado pelo vizinho mais próximo sobre os pontos (X, Y em jardas).
local function vizinhoMaisProximo(X, Y)
  local n = #X
  if n < 2 then return 0 end
  local visitado, atual, total = {true}, 1, 0
  for _ = 2, n do
    local melhor, menor = nil, math.huge
    local ax, ay = X[atual], Y[atual]
    for j = 2, n do
      if not visitado[j] then
        local dx, dy = X[j] - ax, Y[j] - ay
        local d = dx * dx + dy * dy
        if d < menor then melhor, menor = j, d end
      end
    end
    total = total + menor ^ 0.5
    visitado[melhor] = true
    atual = melhor
  end
  return total + ((X[atual] - X[1]) ^ 2 + (Y[atual] - Y[1]) ^ 2) ^ 0.5
end

local function sugestaoDoMapa(R, GM, mapa, tipos, velocidade, fracaoEvitada, cicloMinimo, parteNascida)
  local okTamanho, largura, altura = pcall(R.Dragons.GetZoneSize, R.Dragons, mapa)
  if not okTamanho or type(largura) ~= "number" or type(altura) ~= "number" or largura <= 0 or altura <= 0 then return nil end
  local grade = fracaoEvitada > 0 and gradeDeInimigos(mapa) or false
  local RV = G.relevo and G.relevo.temChao and G.relevo
  local relevoDoMapa, semChao = (RV and RV.fator(mapa)) or 1, 0
  -- cada nó: posição em jardas, coordenada do Routes e monstros por perto
  local porMaterial = {}
  for _, c in ipairs(tipos) do
    local nos = type(GM.gmdbs[c.tipo]) == "table" and GM.gmdbs[c.tipo][mapa]
    for onde, no in pairs(type(nos) == "table" and nos or {}) do
      if type(onde) == "number" then
        local nomeDoNo = GM:GetNameForNode(c.tipo, no)
        if nomeDoNo then
          local e = porMaterial[nomeDoNo]
          if not e then e = {nome = nomeDoNo, tipo = c.tipo, nosDele = {}}; porMaterial[nomeDoNo] = e end
          local x, y = GM:DecodeLoc(onde)
          if RV and RV.temChao(mapa, x, y) == false then
            semChao = semChao + 1      -- sem chão andável por perto (parede, caverna): não entra em rota nenhuma
          else
            local perigo, celula = 0, nil
            if grade then perigo, celula = perigoEm(grade, x, y) end
            e.nosDele[#e.nosDele + 1] = {x = x * largura, y = y * altura, id = R:getID(x, y), perigo = perigo, celula = celula}
          end
        end
      end
    end
  end
  local materiais, fora, perigos = {}, {}, {}
  for nomeDoNo, e in pairs(porMaterial) do
    local id = itemDoNo(e.tipo, nomeDoNo)
    e.id = id
    e.unidade = valorDaUnidade(id)
    if RAROS[nomeDoNo] then fora[#fora + 1] = {nome = nomeDoNo, nos = #e.nosDele, motivo = "raro"}
    elseif not e.unidade then fora[#fora + 1] = {nome = nomeDoNo, nos = #e.nosDele, motivo = "sem preço"}
    else
      e.lotus = Rotas.lotusPorNo(id) * parteNascida
      e.porNo = e.unidade * Rotas.porNo(e.tipo, id) * parteNascida + e.lotus
      materiais[#materiais + 1] = e
      for _, n in ipairs(e.nosDele) do perigos[#perigos + 1] = n.perigo end
    end
  end
  -- com a opção ligada: sai a fração dos nós com mais monstros por perto (se forem monstros bastantes)
  local limite, tirar, celulasCheias, evitados = math.huge, {}, {}, 0
  if grade and #perigos > 0 then
    table.sort(perigos)
    limite = math.max(PERIGO_MINIMO, perigos[math.max(1, math.floor(#perigos * (1 - fracaoEvitada)))])
  end
  -- as áreas cheias de inimigos: as células da grade deles que, pela mesma medida dos nós (a célula mais um quarto
  -- das vizinhas), passam do limite que tira os nós. Com o relevo, o caminho a pé desvia delas quando há outro
  -- jeito: é o mesmo lugar de onde os nós saíram, e não só o miolo dele.
  local caras, quantasCaras = {}, 0
  if grade and limite < math.huge then
    for celula = 0, LADO_DA_GRADE * LADO_DA_GRADE - 1 do
      local perto = perigoEm(grade, (celula % LADO_DA_GRADE + 0.5) / LADO_DA_GRADE, (math.floor(celula / LADO_DA_GRADE) + 0.5) / LADO_DA_GRADE)
      if perto > limite then caras[celula] = true; quantasCaras = quantasCaras + 1 end
    end
  end
  -- Nó cercado: fica num bolsão calmo, mas com metade ou mais das oito células em volta cheias de inimigos. Só se
  -- chega a ele atravessando a área evitada (ida e volta), então sai junto com os dela.
  local function cercado(celula)
    if not celula or quantasCaras == 0 then return false end
    local linha, coluna, quantas = math.floor(celula / LADO_DA_GRADE), celula % LADO_DA_GRADE, 0
    for dl = -1, 1 do
      for dc = -1, 1 do
        local l, c = linha + dl, coluna + dc
        if (dl ~= 0 or dc ~= 0) and l >= 0 and l < LADO_DA_GRADE and c >= 0 and c < LADO_DA_GRADE and caras[l * LADO_DA_GRADE + c] then quantas = quantas + 1 end
      end
    end
    return quantas >= Rotas.CERCADO
  end
  table.sort(materiais, function(a, b)
    if a.porNo ~= b.porNo then return a.porNo > b.porNo end
    return a.nome < b.nome
  end)
  local X, Y, valor, nosNaConta, melhor = {}, {}, 0, 0, nil
  for k, e in ipairs(materiais) do
    e.ficam = 0
    for _, n in ipairs(e.nosDele) do
      if n.perigo > limite or cercado(n.celula) then
        tirar[n.id] = true
        if n.celula then celulasCheias[n.celula] = grade[n.celula] or 0 end
      else
        X[#X + 1], Y[#Y + 1] = n.x, n.y
        e.ficam = e.ficam + 1
      end
    end
    valor = valor + e.porNo * e.ficam
    if #X >= MINIMO_DE_NOS then
      local fatorDaVolta = (agrupar() == 0 and RV and RV.tem(mapa)) and Rotas.FATOR_SEM_AGRUPAR or fatorDoCaminho()
      local metros = vizinhoMaisProximo(X, Y) * fatorDaVolta * relevoDoMapa * METROS_POR_JARDA
      local segundos = metros / velocidade + #X * parteNascida * SEGUNDOS_POR_NO
      local porHora = valor / math.max(segundos, cicloMinimo) * 3600
      if not melhor or porHora > melhor.porHora then
        melhor = {quantas = k, nos = #X, valor = valor, metros = metros, segundos = segundos, porHora = porHora, ciclo = math.max(segundos, cicloMinimo)}
      end
    end
  end
  if not melhor then return nil end
  melhor.mapa, melhor.materiais, melhor.tirar = mapa, {}, {}
  melhor.relevo, melhor.semChao, melhor.comRelevo = relevoDoMapa, semChao, (RV and RV.tem(mapa)) or false
  melhor.caro = quantasCaras > 0 and {lado = LADO_DA_GRADE, celulas = caras, peso = Volta.PESO_DOS_INIMIGOS} or nil
  melhor.areasCaras = quantasCaras
  -- para a ordem da volta (rota criada no Routes): os nós que ficam, em jardas dentro do mapa, e o tamanho dele
  melhor.pontos, melhor.largura, melhor.altura, melhor.deLotus = {}, largura, altura, 0
  for k, e in ipairs(materiais) do
    if k <= melhor.quantas then
      for _, n in ipairs(e.nosDele) do
        if not tirar[n.id] then melhor.pontos[#melhor.pontos + 1] = {x = n.x, y = n.y, nome = e.nome, cor = k, id = e.id, rid = n.id} end
      end
      melhor.materiais[#melhor.materiais + 1] = {nome = e.nome, nos = e.ficam, unidade = e.unidade, total = e.porNo * e.ficam, tirados = #e.nosDele - e.ficam}
      melhor.deLotus = melhor.deLotus + e.lotus * e.ficam
      evitados = evitados + (#e.nosDele - e.ficam)
      for _, n in ipairs(e.nosDele) do if tirar[n.id] then melhor.tirar[n.id] = true end end
    else
      fora[#fora + 1] = {nome = e.nome, nos = #e.nosDele, motivo = "não paga o caminho a mais", unidade = e.unidade}
    end
  end
  -- as células mais cheias entre as evitadas viram áreas que o caminho contorna
  local cheias = {}
  for celula, quantos in pairs(celulasCheias) do cheias[#cheias + 1] = {celula = celula, quantos = quantos} end
  table.sort(cheias, function(a, b) if a.quantos ~= b.quantos then return a.quantos > b.quantos end return a.celula < b.celula end)
  melhor.areas = {}
  for k = 1, math.min(AREAS_PROIBIDAS, #cheias) do
    local linha, coluna = math.floor(cheias[k].celula / LADO_DA_GRADE), cheias[k].celula % LADO_DA_GRADE
    local x1, y1, x2, y2 = coluna / LADO_DA_GRADE, linha / LADO_DA_GRADE, (coluna + 1) / LADO_DA_GRADE, (linha + 1) / LADO_DA_GRADE
    melhor.areas[k] = {route = {R:getID(x1, y1), R:getID(math.min(0.9999, x2), y1), R:getID(math.min(0.9999, x2), math.min(0.9999, y2)), R:getID(x1, math.min(0.9999, y2))}}
  end
  melhor.fora, melhor.evitados = fora, evitados
  melhor.semDadoDeInimigos = fracaoEvitada > 0 and not grade
  local okZona, zona = pcall(R.GetZoneName, mapa)
  melhor.zona = (okZona and zona) or ("mapa " .. tostring(mapa))
  melhor.nome = PREFIXO_DA_ROTA .. melhor.zona
  return melhor
end

-- As melhores combinações, do maior ouro por hora para o menor. A conta é refeita quando muda o rendimento por
-- nó, a montaria, a opção dos inimigos ou os preços carregados.
local function sugestoesDeRota()
  if not sugestoesDisponiveis() then return nil end
  local evitar, qualEvitar = evitarInimigos()
  local tipos = coletasDoPersonagem()
  local nomes = {}
  for _, c in ipairs(tipos) do nomes[#nomes + 1] = c.tipo end
  local assinatura = Rotas.porNo("Herb Gathering") .. ":" .. Rotas.porNo("Mining") .. ":" .. montaria() .. ":" .. renascimento() .. ":" .. nascidos() .. ":" .. qualEvitar .. ":" .. agrupar() .. ":" .. table.concat(nomes, "+") .. ":" .. tostring(D.coletado)
    .. ":" .. tostring(G.relevo and G.relevo.trocas)
    .. ":" .. tostring(UnitLevel and UnitLevel("player"))      -- o peso dos inimigos depende do nível
  if sugestoesGuardadas and assinaturaDasSugestoes == assinatura then return sugestoesGuardadas end
  local R, GM = fontesDosNos()
  local velocidade, saida = METROS_POR_SEGUNDO_A_PE * (1 + montaria() / 100), {}
  for _, mapa in ipairs(mapasComNos(GM, tipos)) do
    local ok, sugestao = pcall(sugestaoDoMapa, R, GM, mapa, tipos, velocidade, evitar.fracao, renascimento() * 60, nascidos() / 100)
    if ok and sugestao then saida[#saida + 1] = sugestao end
  end
  if G.relevo and G.relevo.soltar then G.relevo.soltar() end
  table.sort(saida, function(a, b)
    if a.porHora ~= b.porHora then return a.porHora > b.porHora end
    return a.zona < b.zona
  end)
  for k = #saida, SUGESTOES_NA_TELA + 1, -1 do saida[k] = nil end
  sugestoesGuardadas, assinaturaDasSugestoes = saida, assinatura
  return saida
end
G.sugestoesDeRota = sugestoesDeRota

-- Que fração dos nós precisa estar nascida para a volta prevista num mapa dar o ritmo medido numa sessão de farm
-- (segundos por nó colhido). A volta custa o mesmo andar com poucos ou muitos nós nascidos; o que muda é quantos
-- se colhem nela: fração = tempo de andar / (nós da rota x (segundos medidos por nó - segundos gastos no nó)).
-- É uma fração "efetiva": o tempo perdido em luta e os nós que outro jogador levou caem nela. De 5 a 100, ou nil.
function Rotas.nascidosPelaSessao(mapa, segundosPorNo)
  if not sugestoesDisponiveis() or type(segundosPorNo) ~= "number" or segundosPorNo <= SEGUNDOS_POR_NO then return nil end
  local R, GM = fontesDosNos()
  local evitar = evitarInimigos()
  local velocidade = METROS_POR_SEGUNDO_A_PE * (1 + montaria() / 100)
  local ok, s = pcall(sugestaoDoMapa, R, GM, mapa, (coletasDoPersonagem()), velocidade, evitar.fracao, renascimento() * 60, nascidos() / 100)
  if not ok or type(s) ~= "table" or (s.nos or 0) < 1 then return nil end
  local fracao = (s.metros / velocidade) / (s.nos * (segundosPorNo - SEGUNDOS_POR_NO))
  return math.max(5, math.min(100, fracao * 100)), s
end

-- ---- A volta: ordem de visita, relevo e agrupamento ----
-- Até a 1.66 o addon também desenhava a rota no meio da tela; saiu na 1.67 (o FarmHud faz isso com as linhas do Routes).
Volta.PERTO_DAS_PARADAS, Volta.OLHADAS_ENTRE_PARADAS = 500, 8000   -- agrupando: até onde uma parada confere o caminho às vizinhas
-- Relevo: cada nó confere o caminho a pé até os VIZINHOS mais próximos a menos de PERTO_A_PE jardas, POR_VEZ a cada
-- quadro do jogo (para não travar); par sem caminho na grade conta SEM_CAMINHO vezes a reta.
Volta.VIZINHOS, Volta.PERTO_A_PE, Volta.POR_VEZ, Volta.SEM_CAMINHO = 8, 250, 15, 4
Volta.DESVIO = 3           -- agrupando: o nó entra no grupo se o caminho a pé até a parada não passa disto vezes o raio
Volta.TRECHOS_POR_VEZ = 5   -- trechos da rota do Routes que ganham o contorno a cada passada
Volta.PESO_DOS_INIMIGOS = 4 -- com "evitar inimigos", andar por uma área cheia deles custa isto vezes a distância

-- A ordem de visita mais curta que dá para achar depressa: começa pelo vizinho mais próximo e depois desfaz os
-- cruzamentos (2-opt: se trocar dois trechos encurta a volta, troca), até não haver mais o que trocar ou cansar.
-- Devolve a lista na ordem e os tamanhos da volta, antes e depois, em jardas.
function Volta.ordenar(pontos, dist)
  local function d(a, b) return dist and dist(a, b) or ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) ^ 0.5 end
  local c, falta, atual = {}, {}, pontos[1]
  for k = 2, #pontos do falta[#falta + 1] = pontos[k] end
  c[1] = atual
  while #falta > 0 do
    local melhor, menor = 1, math.huge
    for k, p in ipairs(falta) do
      local dp = d(p, atual)
      if dp < menor then melhor, menor = k, dp end
    end
    atual = table.remove(falta, melhor)
    c[#c + 1] = atual
  end
  local n = #c
  local function volta()
    local total = 0
    for k = 1, n do total = total + d(c[k], c[k % n + 1]) end
    return total
  end
  local antes = volta()
  if n >= 4 then
    for _ = 1, 12 do
      local melhorou = false
      for i = 1, n - 2 do
        local a, b = c[i], c[i + 1]
        local dab = d(a, b)
        for j = i + 2, n do
          if not (i == 1 and j == n) then
            local e, f = c[j], c[j % n + 1]
            if dab + d(e, f) > d(a, e) + d(b, f) + 0.01 then
              local lo, hi = i + 1, j
              while lo < hi do c[lo], c[hi] = c[hi], c[lo]; lo, hi = lo + 1, hi - 1 end
              b = c[i + 1]
              dab = d(a, b)
              melhorou = true
            end
          end
        end
      end
      if not melhorou then break end
    end
  end
  return c, antes, volta()
end

-- Relevo, primeira parte: vê que nós têm chão andável por perto e lista os pares de vizinhos a conferir.
-- Devolve nil sem grade para o mapa (ou com o ajuste em "linha reta"); aí vale a ordem pela reta.
function Volta.prepararRelevo(mapa, s)
  for _, p in ipairs(s.pontos) do p.semChao, p.parada = nil, nil end
  local R = G.relevo
  if not (R and R.grade and R.grade(mapa)) then return nil end
  local bons, semChao = {}, 0
  for _, p in ipairs(s.pontos) do
    p.fx, p.fy = p.x / s.largura, p.y / s.altura
    p.semChao = (not R.temChao(mapa, p.fx, p.fy)) or nil
    if p.semChao then semChao = semChao + 1 else bons[#bons + 1] = p end
  end
  local pares, visto = {}, {}
  for _, a in ipairs(bons) do
    local perto = {}
    for _, b in ipairs(bons) do
      if b ~= a then
        local d = ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) ^ 0.5
        if d <= Volta.PERTO_A_PE then perto[#perto + 1] = {b, d} end
      end
    end
    table.sort(perto, function(x, y) return x[2] < y[2] end)
    for k = 1, math.min(Volta.VIZINHOS, #perto) do
      local b = perto[k][1]
      local chave = a.k < b.k and (a.k * 100000 + b.k) or (b.k * 100000 + a.k)
      if not visto[chave] then
        visto[chave] = true
        pares[#pares + 1] = {a, b, perto[k][2], chave}
      end
    end
  end
  return {caro = s.caro, mapa = mapa, bons = bons, semChao = semChao, pares = pares, feito = 0, aPe = {}, reta = 0, andado = 0, semCaminho = 0,
    visto = visto, semLigacao = {}}
end

-- Relevo, entre a primeira conta e a ordem: junta em paradas os nós que se veem uns dos outros, isto é, a até `raio`
-- jardas em linha reta (é assim que o rastreio mostra a erva no minimapa), desde que haja caminho a pé conferido entre
-- eles e ele não passe de Volta.DESVIO vezes o raio (até a 1.66 o raio era medido a pé). A cada vez entra como parada o nó que alcança mais nós ainda sem parada; depois
-- cada nó fica com a parada mais perto. A parada é sempre um nó de verdade, que tem chão. Acrescenta a r.pares os
-- pares de paradas vizinhas ainda não conferidos (mais longe que os de nós, com limite maior: o quinto valor).
-- Sem nada para juntar (ou sobrando menos de duas paradas), não mexe em nada e a rota segue nó a nó.
function Volta.agrupar(r, raio)
  local perto = {}
  for _, p in ipairs(r.bons) do perto[p.k] = {} end
  for _, par in ipairs(r.pares) do
    local d = r.aPe[par[4]]
    -- a erva aparece no minimapa pela linha reta (par[3]); o desvio até ela é a pé, e não pode ser um contorno enorme
    if d and par[3] <= raio and d <= raio * Volta.DESVIO and not r.semLigacao[par[4]] then
      local a, b = par[1], par[2]
      perto[a.k][#perto[a.k] + 1] = {b, d}
      perto[b.k][#perto[b.k] + 1] = {a, d}
    end
  end
  local falta, quantos, paradas, ehParada = {}, #r.bons, {}, {}
  for _, p in ipairs(r.bons) do falta[p.k] = true end
  while quantos > 0 do
    local melhor, cobre = nil, 0
    for _, p in ipairs(r.bons) do
      if not ehParada[p.k] then
        local n = falta[p.k] and 1 or 0
        for _, v in ipairs(perto[p.k]) do if falta[v[1].k] then n = n + 1 end end
        if n > cobre then melhor, cobre = p, n end
      end
    end
    if not melhor then break end
    ehParada[melhor.k] = true
    paradas[#paradas + 1] = melhor
    if falta[melhor.k] then falta[melhor.k], quantos = nil, quantos - 1 end
    for _, v in ipairs(perto[melhor.k]) do
      if falta[v[1].k] then falta[v[1].k], quantos = nil, quantos - 1 end
    end
  end
  if #paradas < 2 or #paradas >= #r.bons then return nil end
  local grupos = {}
  for _, p in ipairs(paradas) do grupos[p.k] = {p} end
  for _, p in ipairs(r.bons) do
    p.parada = ehParada[p.k] or false
    if not p.parada then
      local dona, menor
      for _, v in ipairs(perto[p.k]) do
        if ehParada[v[1].k] and (not menor or v[2] < menor) then dona, menor = v[1], v[2] end
      end
      if dona then
        grupos[dona.k][#grupos[dona.k] + 1] = p
      else           -- não devia acontecer; se acontecer, o nó vira parada e nada se perde
        p.parada, ehParada[p.k] = true, true
        paradas[#paradas + 1] = p
        grupos[p.k] = {p}
      end
    end
  end
  for _, a in ipairs(paradas) do
    local vizinhas = {}
    for _, b in ipairs(paradas) do
      if b ~= a then
        local d = ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) ^ 0.5
        if d <= Volta.PERTO_DAS_PARADAS then vizinhas[#vizinhas + 1] = {b, d} end
      end
    end
    table.sort(vizinhas, function(x, y) return x[2] < y[2] end)
    for k = 1, math.min(Volta.VIZINHOS, #vizinhas) do
      local b = vizinhas[k][1]
      local chave = a.k < b.k and (a.k * 100000 + b.k) or (b.k * 100000 + a.k)
      if not r.visto[chave] then
        r.visto[chave] = true
        r.pares[#r.pares + 1] = {a, b, vizinhas[k][2], chave, Volta.OLHADAS_ENTRE_PARADAS}
      end
    end
  end
  r.paradas, r.grupos, r.raio, r.perto = paradas, grupos, raio, perto
  return paradas
end

-- Agrupada, nó por nó: o nó do grupo custa, a cada volta, a ida e volta da parada até ele vezes a fração de nós
-- nascidos; como parada, custa o que a volta alonga para passar por ele (a inserção mais barata na ordem das paradas).
-- Quando ser parada sai mais barato, ele vira parada. Depois cada nó de grupo fica com a parada mais perto a pé entre
-- as que o veem. Assim o raio largo junta o que está perto e deixa na volta o que ficaria com um desvio comprido.
function Volta.promover(r, dist)
  local f = nascidos() / 100
  local ordem = Volta.ordenar(r.paradas, dist)
  local promovidos = 0
  for _ = 1, 3 do
    local mudou = false
    for _, parada in ipairs({unpack(r.paradas)}) do
      local grupo, fica = r.grupos[parada.k], {parada}
      for i = 2, #grupo do
        local p = grupo[i]
        local agrupado = f * 2 * dist(p, parada)
        local onde, menor = nil, agrupado
        for k = 1, #ordem do
          local a, b = ordem[k], ordem[k % #ordem + 1]
          local custo = dist(a, p) + dist(p, b) - dist(a, b)
          if custo < menor then onde, menor = k, custo end
        end
        if onde then
          table.insert(ordem, onde + 1, p)
          p.parada = true
          r.paradas[#r.paradas + 1] = p
          r.grupos[p.k] = {p}
          promovidos, mudou = promovidos + 1, true
        else
          fica[#fica + 1] = p
        end
      end
      r.grupos[parada.k] = fica
    end
    if not mudou then break end
    -- cada nó de grupo vai para a parada mais perto a pé entre as que o veem
    local novos = {}
    for _, parada in ipairs(r.paradas) do novos[parada.k] = {parada} end
    for _, parada in ipairs(r.paradas) do
      for i = 2, #r.grupos[parada.k] do
        local p = r.grupos[parada.k][i]
        local dona, menor = parada, dist(p, parada)
        for _, v in ipairs(r.perto[p.k]) do
          if v[1].parada == true and v[2] < menor then dona, menor = v[1], v[2] end
        end
        novos[dona.k][#novos[dona.k] + 1] = p
      end
    end
    r.grupos = novos
  end
  r.promovidos = promovidos
end

-- Relevo, segunda parte: confere mais `quantos` pares e, quando acabam, refaz a ordem da volta com as distâncias a
-- pé. Par não conferido (longe demais) conta a reta vezes o fator médio do mapa, para não levar vantagem.
-- Devolve true quando terminou; r.caminho é a ordem nova, r.daReta quanto mediria a pé a ordem antiga.
function Volta.refinar(r, quantos)
  local R = G.relevo
  local gasto = 0
  while gasto < quantos do
    local par = r.pares[r.feito + 1]
    if not par then break end
    r.feito = r.feito + 1
    gasto = gasto + (par[5] and 3 or 1)      -- par de paradas é mais longo: conta por três
    local d, motivo, _, comCusto = R.caminho(r.mapa, par[1].fx, par[1].fy, par[2].fx, par[2].fy, par[5] or 3000, r.caro)
    if not d and motivo == "longe demais" and not par[5] then
      -- o limite curto estourou: mais uma tentativa, com o limite dos pares de paradas
      gasto = gasto + 3
      d, motivo, _, comCusto = R.caminho(r.mapa, par[1].fx, par[1].fy, par[2].fx, par[2].fy, Volta.OLHADAS_ENTRE_PARADAS, r.caro)
    end
    if d then
      d = math.max(comCusto or d, par[3])    -- com "evitar inimigos", o trecho que cruza área cheia conta mais
      r.aPe[par[4]] = d
      r.reta, r.andado = r.reta + par[3], r.andado + d
    elseif motivo == "longe demais" then
      r.longe = (r.longe or 0) + 1      -- não conferido não é sem caminho: vale a reta vezes o fator médio (dist, abaixo)
    else
      r.aPe[par[4]] = par[3] * Volta.SEM_CAMINHO
      r.semLigacao[par[4]] = true
      r.semCaminho = r.semCaminho + 1
    end
  end
  if r.pronto then return true end
  if r.feito < #r.pares then return false end
  if not r.agrupou then
    -- os pares de nós acabaram: é a hora de juntar em paradas, e aí há os pares de paradas para conferir
    r.agrupou = true
    local raio = agrupar() / METROS_POR_JARDA
    if raio > 0 and #r.bons >= 3 then
      Volta.agrupar(r, raio)
      if r.feito < #r.pares then return false end
    end
  end
  r.fator = r.reta > 0 and math.max(1, r.andado / r.reta) or 1
  local function dist(a, b)
    local chave = a.k < b.k and (a.k * 100000 + b.k) or (b.k * 100000 + a.k)
    return r.aPe[chave] or ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) ^ 0.5 * r.fator
  end
  -- Agrupada, a volta liga as paradas e aos outros nós só se vai quando a erva aparece: a conta dela soma, para a
  -- fração dos nós que se supõe nascida, a ida e volta da parada até o nó. Só fica agrupada se isso der menos que a
  -- volta nó a nó; em mapa de nós espalhados (ou com muito nó nascido) agrupar não encurta, e a rota segue como era.
  if r.paradas then
    -- quanto custa a volta agrupada: a volta pelas paradas mais os desvios esperados até os nós dos grupos
    local function custo()
      local _, _, volta = Volta.ordenar(r.paradas, dist)
      local desvio = 0
      for _, parada in ipairs(r.paradas) do
        for _, p in ipairs(r.grupos[parada.k]) do
          if p ~= parada then desvio = desvio + 2 * dist(p, parada) end
        end
      end
      return volta, desvio * nascidos() / 100
    end
    local agrupada, desvio = custo()
    do
      -- nó por nó (Volta.promover); se a conta piorar, fica como estava
      local paradas, grupos = {unpack(r.paradas)}, {}
      for k, g in pairs(r.grupos) do grupos[k] = {unpack(g)} end
      Volta.promover(r, dist)
      local agrupada2, desvio2 = custo()
      if agrupada2 + desvio2 < agrupada + desvio then
        agrupada, desvio = agrupada2, desvio2
      else
        for _, p in ipairs(r.bons) do p.parada = false end
        for _, p in ipairs(paradas) do p.parada = true end
        r.paradas, r.grupos, r.promovidos = paradas, grupos, 0
      end
    end
    local _, _, noANo = Volta.ordenar(r.bons, dist)
    r.desvio, r.noANo = desvio, noANo
    if agrupada + r.desvio >= noANo or #r.paradas >= #r.bons then
      for _, p in ipairs(r.bons) do p.parada = nil end
      r.paradas, r.grupos, r.semGanho = nil, nil, true
    end
  end
  local daVolta = r.paradas or r.bons
  if #daVolta >= 2 then
    local _
    r.caminho, _, r.depois = Volta.ordenar(daVolta, dist)
    local pelaReta, total = Volta.ordenar(daVolta), 0
    for k = 1, #pelaReta do total = total + dist(pelaReta[k], pelaReta[k % #pelaReta + 1]) end
    r.daReta = total
  end
  r.pronto = true
  return true
end

Rotas.volta = Volta
G.volta = Volta

-- Cria no Routes a rota de uma sugestão e manda o próprio Routes agrupar e otimizar, em segundo plano. Usa a
-- função do Routes que refaz uma rota a partir da lista de materiais (RecreateRoute), a mesma do botão dele.
-- Com a opção dos inimigos, tira da rota os nós evitados e passa ao otimizador as áreas a contornar.
-- Devolve true, ou nil e o motivo.
local function criarRotaNoRoutes(s)
  local R = _G.Routes
  if not rotasDisponiveis() then
    return nil, "para desenhar a rota no mapa do jogo é preciso ter os addons Routes e GatherMate2."
  end
  if not sugestoesDisponiveis() or type(R.RecreateRoute) ~= "function" or type(R.TSP) ~= "table" then
    return nil, "esta versão do Routes não deixa outro addon criar rotas."
  end
  if R.TSP.IsTSPRunning and R.TSP:IsTSPRunning() or (R.TSP.IsClusterRunning and R.TSP:IsClusterRunning()) then
    return nil, "o Routes já está otimizando uma rota. Espere terminar e tente de novo."
  end
  if Volta.contaDe and agora() - (Volta.contaDesde or 0) < 180 then
    return nil, "ainda estou montando a rota \"" .. Volta.contaDe .. "\". Espere o aviso de pronta e tente de novo."
  end
  local doMapa = R.db.global.routes[s.mapa]
  if type(doMapa) ~= "table" then return nil, "o Routes não tem lugar para rotas neste mapa." end
  local anterior = rawget(doMapa, s.nome)
  local selecao = {}
  for _, e in ipairs(s.materiais) do selecao[e.nome] = e.nome end
  doMapa[s.nome] = {route = {}, selection = selecao, db_type = {}, taboos = {}, taboolist = {}}
  local ok, erro = pcall(R.RecreateRoute, R, s.mapa, s.nome)
  local rota = R.db.global.routes[s.mapa][s.nome]
  if not ok or type(rota) ~= "table" or type(rota.route) ~= "table" or #rota.route == 0 then
    R.db.global.routes[s.mapa][s.nome] = anterior      -- a rota que já existia continua lá
    return nil, "o Routes não conseguiu montar a rota" .. (ok and "." or (": " .. tostring(erro)))
  end
  -- os nós evitados saem antes de agrupar (aqui a rota ainda é a lista simples de nós)
  if s.tirar and next(s.tirar) then
    local ficam = {}
    for _, coordenada in ipairs(rota.route) do
      if not s.tirar[coordenada] then ficam[#ficam + 1] = coordenada end
    end
    if #ficam > 0 then
      rota.route = ficam
      local okL, comprimento = pcall(R.TSP.PathLength, R.TSP, ficam, s.mapa)
      if okL and type(comprimento) == "number" then rota.length = comprimento end
    end
  end
  local function redesenhar()
    pcall(function() R:DrawWorldmapLines(); R:DrawMinimapLines(true) end)
    if janela and janela:IsShown() and G.remontarJanela then G.remontarJanela() end
  end
  -- Com o relevo do mapa, a ordem é a do caminho a pé feita aos poucos; o otimizador do
  -- Routes, que só conhece a linha reta, fica de fora. Os nós sem chão por perto já não estão na sugestão.
  -- Depois, as dobras do contorno de cada trecho entram na rota como pontos de passagem: é assim que as linhas do
  -- próprio Routes, no mapa e no minimapa, dão a volta na parede (ele liga cada ponto ao seguinte com um traço reto).
  for k, p in ipairs(s.pontos or {}) do p.k = k end
  local relevo = s.pontos and Volta.prepararRelevo(s.mapa, s)
  if relevo then
    local conta = Volta.contaDoRoutes or CreateFrame("Frame")
    Volta.contaDoRoutes = conta
    Volta.contaDe, Volta.contaDesde = s.nome, agora()
    local ordem, trecho, nova, passagens, ehNo, quantasPassagens, meta, nosDaRota
    conta:SetScript("OnUpdate", function(self)
      if not ordem then
        local okR, pronto = pcall(Volta.refinar, relevo, Volta.POR_VEZ)
        if okR and not pronto then return end
        ordem, trecho, nova, passagens, ehNo, quantasPassagens, nosDaRota = {}, 0, {}, {}, {}, 0, 0
        for _, p in ipairs(okR and relevo.caminho or {}) do
          if p.rid then ordem[#ordem + 1] = p end
        end
        for _, p in ipairs(s.pontos) do if p.rid then ehNo[p.rid] = true end end
        -- agrupada, a rota vai no formato de rota agrupada do próprio Routes: metadata[i] = os nós da parada i
        meta = okR and relevo.grupos and {} or nil
        if #ordem < 2 then
          self:SetScript("OnUpdate", nil)
          Volta.contaDe = nil
          dizer("a rota \"" .. s.nome .. "\" foi criada, mas não consegui ordená-la pelo relevo. Use o botão de otimizar do Routes.")
        end
        return
      end
      for _ = 1, Volta.TRECHOS_POR_VEZ do
        trecho = trecho + 1
        local a = ordem[trecho]
        if not a then break end
        local b = ordem[trecho % #ordem + 1]
        nova[#nova + 1] = a.rid
        nosDaRota = nosDaRota + 1
        if meta then
          local grupo = {a.rid}
          for _, q in ipairs(relevo.grupos[a.k] or {}) do
            if q ~= a and q.rid then grupo[#grupo + 1] = q.rid; nosDaRota = nosDaRota + 1 end
          end
          meta[#nova] = grupo
        end
        local okC, jardas, dobras = pcall(G.relevo.caminho, s.mapa, a.fx, a.fy, b.fx, b.fy, 20000, s.caro)
        if okC and jardas and type(dobras) == "table" then
          for i = 2, #dobras - 1 do
            -- cada ponto da rota do Routes fica com uma coordenada só dele: dobra repetida anda um décimo de milésimo
            local id = R:getID(dobras[i][1], dobras[i][2])
            while ehNo[id] or passagens[id] do id = id + 1 end
            nova[#nova + 1] = id
            if meta then meta[#nova] = {id} end
            passagens[id], quantasPassagens = true, quantasPassagens + 1
          end
        end
      end
      if trecho < #ordem then return end
      self:SetScript("OnUpdate", nil)
      Volta.contaDe = nil
      rota.route, rota.metadata, rota.cluster_dist = nova, meta, meta and math.floor(relevo.raio + 0.5) or nil
      rota.gobPassagens, rota.gobNos, rota.gobParadas = passagens, nosDaRota, #ordem
      Rotas.proteger(rota)
      local okL, comprimento = pcall(R.TSP.PathLength, R.TSP, nova, s.mapa)
      rota.length = okL and type(comprimento) == "number" and comprimento or nil
      redesenhar()
      local feita = (meta and (#ordem .. " paradas para " .. nosDaRota .. " nós, ") or (#ordem .. " nós" .. (relevo.semGanho and " (aqui agrupar não encurtava), " or ", ")))
        .. distancia((rota.length or relevo.depois or 0) * METROS_POR_JARDA) .. " a pé, " .. quantasPassagens .. " dobras de contorno"
      dizer("rota \"" .. s.nome .. "\" pronta no Routes, pela ordem do relevo: " .. feita .. ". Linha picada no minimapa? Desmarque \"Draw line gaps\" nas opções do Routes.", "pronta no Routes, pela ordem do relevo: " .. s.zona .. ", " .. feita .. ".")
    end)
    redesenhar()
    return true, "relevo"
  end
  local raio = (R.db.global.defaults and tonumber(R.db.global.defaults.cluster_dist)) or 60
  local function otimizar()
    local okT, estado = pcall(R.TSP.SolveTSPBackground, R.TSP, rota.route, rota.metadata, s.areas or {}, s.mapa, {kicks_per_node = 300, patience_per_node = 30})
    if okT and estado == 1 then
      R.TSP:SetFinishFunction(function(caminho, agrupamento, comprimento)
        rota.route, rota.metadata, rota.length = caminho, agrupamento, comprimento
        redesenhar()
        local feita = #caminho .. " paradas, " .. distancia((tonumber(comprimento) or 0) * METROS_POR_JARDA)
        dizer("rota \"" .. s.nome .. "\" pronta no Routes: " .. feita .. ".", "pronta no Routes: " .. s.zona .. ", " .. feita .. ".")
      end)
    else
      dizer("a rota \"" .. s.nome .. "\" foi criada, mas o Routes não pôde otimizá-la agora. Use o botão de otimizar dele.")
    end
  end
  local okC, estado = pcall(R.TSP.ClusterRouteBackground, R.TSP, rota.route, s.mapa, raio, function(caminho, agrupamento, comprimento)
    rota.route, rota.metadata, rota.length, rota.cluster_dist = caminho, agrupamento, comprimento, raio
    redesenhar()
    otimizar()
  end)
  if not okC or estado ~= 1 then otimizar() end
  redesenhar()
  return true
end
G.criarRotaNoRoutes = criarRotaNoRoutes

-- A rota do campeonato de pesca de Stranglethorn: os pontos em que o cardume de Tastyfish (objeto 180248) pode nascer,
-- em coordenadas do mapa. São os da forever-db de 05/12/2026 (posições do Classic convertidas para o mapa do Forever,
-- não conferidas no jogo). O cardume fica na água, onde a grade do relevo é fechada: aqui a ordem é pela linha reta.
Rotas.CARDUMES = {mapa = 1434, nome = PREFIXO_DA_ROTA .. "Campeonato de pesca",
  24.9,56.3, 25.1,58.1, 24.8,58.3, 24.4,59.1, 26.2,58.3, 22.9,56.4, 22.2,55.9, 22.6,52.8, 24.5,49.9, 24.9,50.2, 25.7,49.3, 26.0,48.8, 27.3,45.8, 27.0,44.3, 27.2,42.3, 27.2,40.0, 27.3,38.8, 28.9,37.7, 31.7,36.5, 32.0,36.4, 32.4,35.6, 33.6,33.0, 34.6,32.2, 35.0,35.4, 35.1,36.3, 30.0,28.2, 29.6,28.5, 30.1,27.4, 29.3,26.7, 28.8,22.1, 28.0,21.7, 26.6,20.2, 24.8,19.7, 23.1,18.7, 21.8,18.6, 21.1,16.3, 19.3,13.8, 23.8,62.5, 24.9,66.2, 25.6,67.1, 34.0,74.7, 34.5,73.3, 35.5,72.6, 36.1,71.5, 36.4,70.0, 33.9,77.9, 31.7,82.0, 30.4,83.6, 27.7,84.2, 26.9,84.9, 25.9,84.1, 26.2,82.5, 41.0,60.6}

-- A rota de pesca que já está no Routes, se houver.
function Rotas.rotaDePesca()
  local R = _G.Routes
  local doMapa = R and R.db and R.db.global and type(R.db.global.routes) == "table" and R.db.global.routes[Rotas.CARDUMES.mapa]
  local r = type(doMapa) == "table" and doMapa[Rotas.CARDUMES.nome]
  return type(r) == "table" and type(r.route) == "table" and r or nil
end

-- Cria (ou refaz) no Routes a rota que passa por todos os pontos de cardume, na ordem da volta mais curta em linha reta.
function Rotas.criarRotaDePesca()
  local R, C = _G.Routes, Rotas.CARDUMES
  if not (R and R.db and R.db.global and type(R.db.global.routes) == "table" and type(R.getID) == "function") then
    return nil, "para criar a rota de pesca é preciso ter o addon Routes."
  end
  local okT, largura, altura = pcall(function() return R.Dragons:GetZoneSize(C.mapa) end)
  if not okT or type(largura) ~= "number" or type(altura) ~= "number" or largura <= 0 or altura <= 0 then largura, altura = 1.5, 1 end
  local pontos = {}
  for i = 1, #C, 2 do
    pontos[#pontos + 1] = {x = C[i] / 100 * largura, y = C[i + 1] / 100 * altura, fx = C[i] / 100, fy = C[i + 1] / 100}
  end
  -- Os cardumes ficam em fila pelo litoral, e o Routes sempre liga o último ponto ao primeiro. Para não sobrar traço
  -- de fechamento cruzando terra e mar, a rota é um caminho aberto (da ponta norte, costa abaixo, pelo vizinho mais
  -- próximo e sem cruzamentos) seguido da volta por cima dele mesmo.
  local function d(a, b) return ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) ^ 0.5 end
  local inicio = 1
  for k, p in ipairs(pontos) do if p.fy < pontos[inicio].fy then inicio = k end end
  local ordem, falta = {table.remove(pontos, inicio)}, pontos
  while #falta > 0 do
    local melhor, menor = 1, math.huge
    for k, p in ipairs(falta) do
      local dp = d(p, ordem[#ordem])
      if dp < menor then melhor, menor = k, dp end
    end
    ordem[#ordem + 1] = table.remove(falta, melhor)
  end
  local n = #ordem
  for _ = 1, 12 do
    local melhorou = false
    for i = 1, n - 1 do
      for j = i + 1, n do
        -- trocar o trecho i+1..j de sentido: sai a ligação i -> i+1 (e j -> j+1, se j não é o fim) e entram i -> j e i+1 -> j+1
        local antes = d(ordem[i], ordem[i + 1]) + (j < n and d(ordem[j], ordem[j + 1]) or 0)
        local depois = d(ordem[i], ordem[j]) + (j < n and d(ordem[i + 1], ordem[j + 1]) or 0)
        if antes > depois + 0.01 then
          local lo, hi = i + 1, j
          while lo < hi do ordem[lo], ordem[hi] = ordem[hi], ordem[lo]; lo, hi = lo + 1, hi - 1 end
          melhorou = true
        end
      end
    end
    if not melhorou then break end
  end
  local jardas, rota, usado = 0, {}, {}
  for k = 2, n do jardas = jardas + d(ordem[k - 1], ordem[k]) end
  local function poe(p)
    local id = R:getID(p.fx, p.fy)
    while usado[id] do id = id + 1 end     -- na volta, o mesmo ponto anda um décimo de milésimo: o Routes quer cada um só seu
    usado[id] = true
    rota[#rota + 1] = id
  end
  for k = 1, n do poe(ordem[k]) end
  for k = n - 1, 2, -1 do poe(ordem[k]) end
  if type(R.db.global.routes[C.mapa]) ~= "table" then R.db.global.routes[C.mapa] = {} end
  local okL, comprimento = pcall(function() return R.TSP:PathLength(rota, C.mapa) end)
  R.db.global.routes[C.mapa][C.nome] = {route = rota, length = (okL and type(comprimento) == "number") and comprimento or jardas,
    selection = {}, db_type = {Fishing = true}, taboos = {}, taboolist = {}, visible = true, gobPesca = true, gobNos = n}
  pcall(function() R:DrawWorldmapLines(); R:DrawMinimapLines(true) end)
  return true, "rota \"" .. C.nome .. "\" criada no Routes, em Stranglethorn: " .. n .. " pontos de cardume, " .. distancia(jardas * METROS_POR_JARDA) .. " de ponta a ponta (a linha vai e volta pelo litoral)"
    .. ". Só parte dos cardumes está ativa de cada vez. Se a linha não aparecer, veja no Routes a opção de mostrar e esconder rotas sozinho."
end
G.criarRotaDePesca = Rotas.criarRotaDePesca

local function linhasDasSugestoes()
  local sugestoes = sugestoesDeRota()
  if not sugestoes then
    return "Rotas sugeridas\nEstes dados ainda não trazem os nós de coleta. Espere a próxima atualização dos dados.", {}
  end
  local tipos, lidas = coletasDoPersonagem()
  local oQue = {}
  for _, c in ipairs(tipos) do oQue[#oQue + 1] = c.nome end
  oQue = table.concat(oQue, " e ")
  local evitar = evitarInimigos()
  local _, _, pelaBase = fontesDosNos()
  if #sugestoes == 0 then
    return "Rotas sugeridas  ·  " .. oQue .. "  ·  nenhum mapa com nós bastantes\n" .. (pelaBase and "A base de nós" or "O GatherMate2") .. " não tem mapa com " .. MINIMO_DE_NOS
      .. " nós de " .. oQue .. " com preço no leilão. Os nós precisam estar importados no GatherMate2 (ervas e minérios são importados à parte).", {}
  end
  local feitas = (rotasDisponiveis() and _G.Routes.db.global.routes) or {}
  local linhas = {}
  for posicao, s in ipairs(sugestoes) do
    local feita = type(feitas[s.mapa]) == "table" and rawget(feitas[s.mapa], s.nome)
    local jaExiste = feita ~= nil and feita ~= false
    local metrosDaFeita = type(feita) == "table" and tonumber(feita.length) and feita.length > 0 and feita.length * METROS_POR_JARDA
    -- a coluna é estreita: o principal material e quantos mais; com a rota criada, isso dá lugar ao estado dela
    local oQueEntra = s.materiais[1].nome .. (#s.materiais > 1 and (" +" .. (#s.materiais - 1)) or "")
    if jaExiste then oQueEntra = "já criada" .. (metrosDaFeita and (", " .. distancia(metrosDaFeita)) or "") end
    -- com a opção dos inimigos ligada, cada mapa diz o que ela mudou nele
    local efeito = ""
    if evitar.fracao > 0 then
      if s.semDadoDeInimigos then efeito = CINZA .. "sem dados · |r"
      elseif s.evitados > 0 then efeito = VERDE .. "-" .. s.evitados .. " nós|r" .. CINZA .. " · |r"
      else efeito = CINZA .. "nada a evitar · |r" end
    end
    linhas[#linhas + 1] = {escolhivel = true, sugestao = s, k = {s.zona, s.valor, s.porHora},
      esq = CINZA .. posicao .. ". |r" .. BRANCO .. s.zona .. "|r" .. CINZA .. " · " .. oQueEntra .. "|r",
      meio = efeito .. redonda(s.valor),
      dir = BRANCO .. redonda(s.porHora) .. "|r" .. CINZA .. "/h · " .. distancia(s.metros) .. " · " .. duracao(s.segundos) .. "|r",
      dica = function(dica)
        dica:AddLine(s.zona .. ": o que colher agora")
        dica:AddLine(s.nos .. " nós · cerca de " .. distancia(s.metros) .. " e " .. duracao(s.segundos) .. " (estimativa)", 1, 1, 1, true)
        dica:AddLine(" ")
        dica:AddLine("Entram na rota:", 0.78, 0.78, 0.78)
        for _, e in ipairs(s.materiais) do
          dica:AddDoubleLine(e.nos .. " nós de " .. e.nome .. CINZA .. " × " .. moeda(e.unidade) .. "|r", moeda(e.total), 1, 1, 1, 1, 1, 1)
        end
        dica:AddDoubleLine(OURO .. (nascidos() == 100 and "Uma volta (teto)|r" or ("Uma volta, com " .. nascidos() .. "% nascidos|r")), OURO .. moeda(s.valor) .. "|r")
        Rotas.avisoDaLotus(dica, s.deLotus)
        dica:AddDoubleLine("Por hora", moeda(s.porHora), 1, 1, 1, 1, 1, 1)
        if s.ciclo > s.segundos + 1 then
          dica:AddLine("A volta leva menos que os " .. renascimento() .. " min de renascimento: a conta por hora supõe uma volta a cada " .. renascimento() .. " min.", 1, 0.82, 0, true)
        end
        if #s.fora > 0 then
          dica:AddLine(" ")
          dica:AddLine("Ficam de fora:", 0.78, 0.78, 0.78)
          for _, e in ipairs(s.fora) do
            dica:AddDoubleLine(e.nos .. " nós de " .. e.nome .. (e.unidade and (CINZA .. " × " .. moeda(e.unidade) .. "|r") or ""), CINZA .. e.motivo .. "|r", 1, 1, 1, 1, 1, 1)
          end
        end
        dica:AddLine(" ")
        if s.evitados > 0 then
          dica:AddLine(s.evitados .. " nós tirados por estarem entre muitos inimigos; " .. (s.comRelevo
            and ("o caminho desvia de " .. (s.areasCaras or 0) .. " áreas cheias deles quando há outro jeito (num vale estreito pode não haver).")
            or ("o caminho contorna " .. #s.areas .. " áreas.")), 1, 0.82, 0, true)
        elseif s.semDadoDeInimigos then
          dica:AddLine("Sem dados de inimigos para este mapa: nada foi evitado.", 1, 0.4, 0.4, true)
        elseif evitar.fracao > 0 then
          dica:AddLine("Nada a evitar aqui: nenhum nó fica entre muitos monstros que ameacem o seu nível (os bem mais fracos não contam). A rota é a mesma com a opção ligada ou desligada.", 1, 0.82, 0, true)
        end
        if s.comRelevo then
          dica:AddLine("Relevo: o caminho a pé aqui é " .. math.floor((s.relevo - 1) * 100 + 0.5) .. "% mais longo que a reta, e a conta já inclui isso."
            .. (s.semChao > 0 and (" " .. s.semChao .. " nós sem caminho a pé conhecido (parede, caverna, ilha) ficaram de fora.") or "")
            .. ((G.relevo and G.relevo.estimados and G.relevo.estimados(s.mapa) >= 3) and (" Cerca de " .. G.relevo.estimados(s.mapa) .. "% dos nós deste mapa dependem de rampa estimada pelo terreno, não conferida no jogo.") or ""), 0.37, 0.83, 0.37, true)
        end
        if metrosDaFeita then
          dica:AddLine("A rota \"" .. s.nome .. "\" já está no Routes, com " .. distancia(metrosDaFeita) .. " (pela linha que o Routes desenha). Criar de novo a refaz com os ajustes de agora.", 1, 1, 1, true)
        end
        if pelaBase then
          dica:AddLine("Nós da base do site (ForeverNodes, registros de jogadores no Forever). Com os addons Routes e GatherMate2, um botão desenha a rota no mapa do jogo.", 0.6, 0.6, 0.6, true)
        else
          dica:AddLine(s.comRelevo and ("O botão cria a rota \"" .. s.nome .. "\" no Routes já na ordem do caminho a pé, com as dobras do contorno: as linhas do Routes, no mapa e no minimapa, dão a volta nas paredes (e sobem direto o que a montaria sobe). Não use o otimizador do Routes nela: ele desfaz o contorno.")
            or ("O botão cria a rota \"" .. s.nome .. "\" no Routes, que agrupa e otimiza o caminho; a distância final pode diferir um pouco desta estimativa."), 0.6, 0.6, 0.6, true)
        end
        dica:AddLine("Preço: o menor entre o anúncio de agora e a média de 7 dias, sem a taxa de 5%. A fração de nós nascidos é um ajuste.", 0.6, 0.6, 0.6, true)
      end}
  end
  local melhor = sugestoes[1]
  return B(#sugestoes) .. (#sugestoes == 1 and " mapa" or " mapas") .. " de " .. oQue .. "  ·  melhor agora: " .. B(melhor.zona) .. "  ·  " .. B(redonda(melhor.porHora)) .. " por hora"
    .. "\n" .. resumoDosAjustes(true)
    .. (pelaBase and " Nós da base do site: sem Routes e GatherMate2." or "")
    .. (lidas and "" or " Profissões não lidas: mostro ervas e minérios."), linhas
end

Rotas.linhasDasRotas = linhasDasRotas
Rotas.linhasDosAjustes = linhasDosAjustes
Rotas.linhasDasSugestoes = linhasDasSugestoes
Rotas.montaria = montaria
Rotas.nascidos = nascidos
Rotas.evitarInimigos = evitarInimigos
Rotas.EVITAR = EVITAR
Rotas.criarRotaNoRoutes = criarRotaNoRoutes
G.unidadesPorNo = Rotas.porNo
Rotas.valorDaUnidade = valorDaUnidade
end

-- ---- Sessão de farm ----
-- Mede o que uma saída para coletar rendeu de verdade: o que entrou nas bolsas (pelo aviso de saque do jogo), quantos
-- nós foram colhidos (pelo lançamento de Herb Gathering, Mining e Skinning) e, quando o mesmo nó é colhido de novo, o
-- intervalo entre as duas colheitas. Serve para acertar os palpites das rotas (unidades por nó e renascimento).
-- GoblinomicsOpcoes.sessao = a sessão aberta ou a última; GoblinomicsOpcoes.sessoes = resumos das anteriores.
-- O addon só lê avisos do jogo: não colhe, não anda e não clica em nada.
local Sessao = {}
do
local PERTO = 0.004            -- fração do mapa: dois lançamentos a menos disso são o mesmo nó (uns 15 a 20 m)
local MESMA_VISITA = 90        -- segundos: lançamentos no mesmo nó dentro disso são a mesma colheita (o veio leva vários golpes)
local JANELA_DO_SAQUE = 5      -- segundos depois do lançamento em que o saque conta como da colheita
local NOS_GUARDADOS, SESSOES_GUARDADAS = 600, 10
local TIPO_DA_MAGIA = {["Herb Gathering"] = "e", ["Mining"] = "m", ["Skinning"] = "c"}
local MAGIAS = {[2366] = "e", [2368] = "e", [3570] = "e", [11993] = "e", [2575] = "m", [2576] = "m", [3564] = "m", [10248] = "m",
  [8613] = "c", [8617] = "c", [8618] = "c", [10768] = "c"}
local conferida, materiaisDoTipo, padroes = false, nil, nil

-- Sessão que ficou aberta ao sair do jogo: fecha na última hora em que o addon viu algo dela.
local function aSessao()
  if type(GoblinomicsOpcoes) ~= "table" then return nil end
  local s = GoblinomicsOpcoes.sessao
  if type(s) ~= "table" or type(s.inicio) ~= "number" then return nil end
  if type(s.itens) ~= "table" then s.itens = {} end
  if type(s.nos) ~= "table" then s.nos = {} end
  if type(s.colhidas) ~= "table" then s.colhidas = {} end
  if type(s.unidades) ~= "table" then s.unidades = {} end
  if not conferida then
    conferida = true
    if not s.fim then
      s.fim = math.max(s.inicio, tonumber(s.visto) or s.inicio)
      -- ficou aberta num /reload, numa saída ou numa queda: entra nas anteriores (até a 1.65 ela se perdia)
      if Sessao.guardar then pcall(Sessao.guardar, s) end
    end
  end
  return s
end

local function emAndamento()
  local s = aSessao()
  return (s and not s.fim) and s or nil
end
Sessao.emAndamento = emAndamento

-- Total da sessão, em cobre, pelo valor conservador das rotas (sem a taxa); e quantas unidades ficaram sem preço.
local function valorDa(s)
  local total, semPreco = 0, 0
  for id, quantos in pairs(s.itens) do
    local unidade = Rotas.valorDaUnidade(id)
    if unidade then total = total + unidade * quantos else semPreco = semPreco + quantos end
  end
  return total, semPreco
end

local function duracaoDa(s)
  return math.max(60, (s.fim or agora()) - s.inicio)
end

function Sessao.iniciar()
  if type(GoblinomicsOpcoes) ~= "table" then return false end
  conferida = true
  GoblinomicsOpcoes.sessao = {inicio = agora(), visto = agora(), itens = {}, nos = {}, colhidas = {}, unidades = {}, revisitas = 0}
  return true
end

function Sessao.encerrar()
  local s = emAndamento()
  if not s then return false end
  s.fim, s.ultima = agora(), nil
  return Sessao.guardar(s)
end

-- Põe o resumo de uma sessão já fechada entre as anteriores.
function Sessao.guardar(s)
  if type(GoblinomicsOpcoes.sessoes) ~= "table" then GoblinomicsOpcoes.sessoes = {} end
  local guardadas = GoblinomicsOpcoes.sessoes
  local total = valorDa(s)
  -- o mapa em que ficou a maior parte dos nós colhidos, e que parte: é o que deixa comparar o ritmo com a rota de lá
  local porMapa, todos, doMapa, quantos = {}, 0, nil, 0
  for _, n in ipairs(s.nos) do
    if n.m then porMapa[n.m] = (porMapa[n.m] or 0) + 1; todos = todos + 1 end
  end
  for m, q in pairs(porMapa) do
    if q > quantos then doMapa, quantos = m, q end
  end
  guardadas[#guardadas + 1] = {inicio = s.inicio, fim = s.fim, valor = total, e = s.colhidas.e, m = s.colhidas.m, c = s.colhidas.c,
    ue = s.unidades.e, um = s.unidades.m, uc = s.unidades.c, menor = s.menor, revisitas = s.revisitas,
    mapa = doMapa, noMapa = todos > 0 and math.floor(quantos / todos * 100 + 0.5) or nil}
  while #guardadas > SESSOES_GUARDADAS do table.remove(guardadas, 1) end
  return true
end

-- O que as sessões guardadas mediram, para os ajustes das rotas:
--   ervasPorNo = unidades de erva por nó (nas sessões com 10 ou mais nós de erva, desde que a erva dobrou), e nosDeErva = sobre quantos nós;
--   nascidos = a fração efetiva de nós nascidos, em % (Rotas.nascidosPelaSessao), nas sessões de 20 ou mais nós com
--              pelo menos 80% deles num mapa só; sessoesComMapa = quantas entraram; menor = o menor renascimento visto.
function Sessao.medidas()
  local guardadas = type(GoblinomicsOpcoes) == "table" and type(GoblinomicsOpcoes.sessoes) == "table" and GoblinomicsOpcoes.sessoes or {}
  local nosE, unidadesE, menor, somaP, pesoP, comMapa = 0, 0, nil, 0, 0, 0
  for _, g in ipairs(guardadas) do
    if type(g) == "table" and type(g.inicio) == "number" and type(g.fim) == "number" then
      local e, m = tonumber(g.e) or 0, tonumber(g.m) or 0
      if e >= 10 and (tonumber(g.ue) or 0) > 0 and g.inicio >= Rotas.ERVA_DOBRADA_EM then nosE, unidadesE = nosE + e, unidadesE + g.ue end
      if tonumber(g.menor) and (not menor or g.menor < menor) then menor = g.menor end
      if g.mapa and (tonumber(g.noMapa) or 0) >= 80 and e + m >= 20 then
        local ok, p = pcall(Rotas.nascidosPelaSessao, g.mapa, math.max(60, g.fim - g.inicio) / (e + m))
        if ok and p then somaP, pesoP, comMapa = somaP + p * (e + m), pesoP + e + m, comMapa + 1 end
      end
    end
  end
  return {ervasPorNo = nosE > 0 and unidadesE / nosE or nil, nosDeErva = nosE, nascidos = pesoP > 0 and somaP / pesoP or nil,
    sessoesComMapa = comMapa, menor = menor}
end

local function ondeEstou()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local mapa = C_Map.GetBestMapForUnit("player")
  local p = mapa and C_Map.GetPlayerMapPosition(mapa, "player")
  if not p then return nil end
  local x, y
  if type(p.GetXY) == "function" then x, y = p:GetXY() else x, y = p.x, p.y end
  if type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) then return nil end
  return mapa, x, y
end

-- Um lançamento de coleta que deu certo. O veio leva vários golpes e a erva às vezes falha e repete: lançamentos
-- seguidos no mesmo lugar são uma colheita só. No mesmo lugar depois de um tempo, é o nó que renasceu.
local function aoColher(tipo)
  local s = emAndamento()
  if not s then return end
  local t = agora()
  s.visto, s.ultima = t, {t = t, tipo = tipo}
  if tipo == "c" then
    s.colhidas.c = (s.colhidas.c or 0) + 1
    return
  end
  local mapa, x, y = ondeEstou()
  if mapa then
    for k = #s.nos, 1, -1 do
      local n = s.nos[k]
      if n.m == mapa and n.tipo == tipo and math.abs(n.x - x) < PERTO and math.abs(n.y - y) < PERTO then
        local intervalo = t - n.t
        n.t = t
        if intervalo <= MESMA_VISITA then return end
        s.revisitas = (s.revisitas or 0) + 1
        if not s.menor or intervalo < s.menor then s.menor = intervalo end
        s.colhidas[tipo] = (s.colhidas[tipo] or 0) + 1
        return
      end
    end
    if #s.nos >= NOS_GUARDADOS then table.remove(s.nos, 1) end
    s.nos[#s.nos + 1] = {m = mapa, x = x, y = y, t = t, tipo = tipo}
  elseif s.semLugar and t - s.semLugar <= MESMA_VISITA then
    s.semLugar = t
    return
  else
    s.semLugar = t
  end
  s.colhidas[tipo] = (s.colhidas[tipo] or 0) + 1
end

-- O que é material de cada coleta (para as unidades por nó não contarem pedra, gema e o resto do saque).
local function ehMaterial(tipo, id)
  if not materiaisDoTipo then
    materiaisDoTipo = {e = {}, m = {}, c = {}}
    for _, z in ipairs(D.coleta or {}) do
      for letra, lista in pairs(materiaisDoTipo) do
        for _, item in ipairs(z[letra] or {}) do lista[item] = true end
      end
      for _, item in ipairs(z.r or {}) do materiaisDoTipo.e[item], materiaisDoTipo.m[item] = true, true end
    end
    for _, item in ipairs(D.couros or {}) do materiaisDoTipo.c[item] = true end
  end
  return materiaisDoTipo[tipo] and materiaisDoTipo[tipo][id] or false
end

-- Os avisos de saque do próprio personagem, a partir dos textos do jogo (com reserva em inglês).
local function osPadroes()
  if padroes then return padroes end
  padroes = {}
  local function juntar(formato, comQuantidade)
    if type(formato) ~= "string" then return end
    local p = formato:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    p = p:gsub("%%s", "(.+)")
    p = p:gsub("%%d", "(%%d+)")
    padroes[#padroes + 1] = {"^" .. p .. "$", comQuantidade}
  end
  juntar(_G.LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.", true)
  juntar(_G.LOOT_ITEM_PUSHED_SELF_MULTIPLE or "You receive item: %sx%d.", true)
  juntar(_G.LOOT_ITEM_SELF or "You receive loot: %s.", false)
  juntar(_G.LOOT_ITEM_PUSHED_SELF or "You receive item: %s.", false)
  return padroes
end

local function aoSaquear(texto)
  local s = emAndamento()
  if not s or type(texto) ~= "string" then return end
  for _, par in ipairs(osPadroes()) do
    local link, quantos = string.match(texto, par[1])
    if link then
      local id = tonumber(string.match(link, "item:(%d+)"))
      quantos = par[2] and tonumber(quantos) or 1
      if not id or not quantos then return end
      local t = agora()
      s.visto = t
      s.itens[id] = (s.itens[id] or 0) + quantos
      local u = s.ultima
      if u and t - u.t <= JANELA_DO_SAQUE and ehMaterial(u.tipo, id) then
        s.unidades[u.tipo] = (s.unidades[u.tipo] or 0) + quantos
      end
      return
    end
  end
end

function Sessao.aoEvento(evento, a, _, c)
  if evento == "CHAT_MSG_LOOT" then
    aoSaquear(a)
  elseif evento == "UNIT_SPELLCAST_SUCCEEDED" and a == "player" then
    local tipo = MAGIAS[c]
    if not tipo and c then
      local nomeDaMagia = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(c)) or (GetSpellInfo and GetSpellInfo(c))
      tipo = nomeDaMagia and TIPO_DA_MAGIA[nomeDaMagia]
    end
    if tipo then aoColher(tipo) end
  else
    return
  end
  if emAndamento() and janela and janela:IsShown() and abaAtual == "coleta" and opcoes.tipoDeColeta == "f" and G.remontarJanela then G.remontarJanela() end
end

local function tempo(segundos)
  local minutos = math.floor(segundos / 60 + 0.5)
  if minutos < 60 then return minutos .. " min" end
  return math.floor(minutos / 60) .. " h " .. (minutos % 60) .. " min"
end

local function maisProximo(valor)
  local melhor
  for _, r in ipairs(Rotas.POR_NO["Herb Gathering"].lista) do
    if not melhor or math.abs(r - valor) < math.abs(melhor - valor) then melhor = r end
  end
  return melhor
end

function Sessao.linhas()
  local s = aSessao()
  local explicacao = "Inicie antes de coletar e encerre ao voltar, pelo botão do rodapé. O addon só lê os avisos do jogo."
  if not s then
    return B("Sessão de farm") .. "  ·  " .. OURO .. "nenhuma em andamento|r\n" .. explicacao, {}
  end
  if not s.fim then s.visto = agora() end
  local total, semPreco = valorDa(s)
  local segundos = duracaoDa(s)
  local porHora = total * 3600 / segundos
  local linhas = {{titulo = "O que a sessão mediu"}}
  for _, par in ipairs({{"e", "Nós de erva colhidos"}, {"m", "Veios minerados"}, {"c", "Criaturas esfoladas"}}) do
    local colhidas, unidades = s.colhidas[par[1]] or 0, s.unidades[par[1]] or 0
    if colhidas > 0 then
      local porNo = unidades / colhidas
      local dir = numero(colhidas * 3600 / segundos, true) .. " por hora  ·  " .. B(numero(porNo, true)) .. " unidades por " .. (par[1] == "c" and "criatura" or "nó")
      if par[1] == "e" and colhidas >= 10 then
        dir = dir .. CINZA .. "  ·  ajuste mais próximo: " .. numero(maisProximo(porNo), true) .. " (o seu está em " .. numero(Rotas.porNo("Herb Gathering"), true) .. ")|r"
      end
      linhas[#linhas + 1] = {esq = par[2], meio = B(colhidas), dir = dir}
    end
  end
  if (s.revisitas or 0) > 0 and s.menor then
    linhas[#linhas + 1] = {esq = "Mesmo nó colhido de novo", meio = B(s.revisitas) .. (s.revisitas == 1 and " vez" or " vezes"),
      dir = "menor intervalo: " .. B(tempo(s.menor)) .. CINZA .. "  ·  o renascimento leva no máximo isso|r"}
  end
  if #linhas == 1 then linhas[#linhas + 1] = {esq = CINZA .. "Nenhuma colheita anotada ainda.|r"} end
  local itens = {}
  for id, quantos in pairs(s.itens) do
    local unidade = Rotas.valorDaUnidade(id)
    itens[#itens + 1] = {id = id, q = quantos, unidade = unidade, total = unidade and unidade * quantos or -1}
  end
  table.sort(itens, function(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return a.id < b.id
  end)
  if #itens > 0 then linhas[#linhas + 1] = {titulo = "O que entrou nas bolsas"} end
  for _, i in ipairs(itens) do
    linhas[#linhas + 1] = {id = i.id, esq = OURO .. i.q .. "x |r" .. nome(i.id), meio = i.unidade and moeda(i.unidade) or (CINZA .. "sem preço|r"),
      dir = i.unidade and moeda(i.total) or (CINZA .. "fora da conta|r")}
  end
  local guardadas = type(GoblinomicsOpcoes.sessoes) == "table" and GoblinomicsOpcoes.sessoes or {}
  local primeira = true
  for k = #guardadas, 1, -1 do
    local g = guardadas[k]
    if type(g) == "table" and g.inicio ~= s.inicio and type(g.fim) == "number" and type(g.inicio) == "number" then
      if primeira then linhas[#linhas + 1] = {titulo = "Sessões anteriores (as mais recentes primeiro)"}; primeira = false end
      local durou = math.max(60, g.fim - g.inicio)
      linhas[#linhas + 1] = {esq = (date and date("%d/%m %H:%M", g.inicio) or "?") .. CINZA .. "  ·  " .. tempo(durou) .. "|r",
        meio = moeda(math.floor((g.valor or 0) * 3600 / durou + 0.5)) .. CINZA .. "/h|r",
        dir = CINZA .. ((g.e or 0) + (g.m or 0)) .. " nós" .. ((g.c or 0) > 0 and ("  ·  " .. g.c .. " esfoladas") or "") .. "  ·  total " .. "|r" .. moeda(g.valor or 0)}
    end
  end
  -- o que as sessões mediram para os ajustes das rotas, ao lado do que os ajustes dizem hoje
  local medido = Sessao.medidas()
  linhas[#linhas + 1] = {titulo = "O que as sessões mediram, para os ajustes das rotas"}
  linhas[#linhas + 1] = {esq = "Unidades por nó de erva", meio = medido.ervasPorNo and B(numero(math.floor(medido.ervasPorNo * 10 + 0.5) / 10, true)) or (CINZA .. "sem medida|r"),
    dir = medido.ervasPorNo and (CINZA .. "em " .. medido.nosDeErva .. " nós  ·  o ajuste está em |r" .. numero(Rotas.porNo("Herb Gathering"), true)) or (CINZA .. "precisa de uma sessão com 10 ou mais nós de erva, desde 18/12|r")}
  linhas[#linhas + 1] = {esq = "Nós nascidos (fração efetiva)", meio = medido.nascidos and B(math.floor(medido.nascidos + 0.5) .. "%") or (CINZA .. "sem medida|r"),
    dir = medido.nascidos and (CINZA .. "em " .. medido.sessoesComMapa .. (medido.sessoesComMapa == 1 and " sessão" or " sessões") .. "  ·  o ajuste está em |r" .. Rotas.nascidos() .. "%")
      or (CINZA .. "precisa de uma sessão de 20 ou mais nós num mapa só (as antigas não guardaram o mapa)|r")}
  linhas[#linhas + 1] = {esq = CINZA .. "Para aplicar: Rotas sugeridas, botão \"Ajustes das rotas\", linha \"Usar o medido nas sessões de farm\".|r"}
  local estado = s.fim and (OURO .. "nenhuma em andamento|r  ·  última: " .. B(tempo(segundos)))
    or (VERDE .. "em andamento|r há " .. B(tempo(segundos)))
  return B("Sessão de farm") .. "  ·  " .. estado .. "  ·  " .. B(redonda(total)) .. (s.fim and "" or " até agora") .. "  ·  " .. B(redonda(porHora)) .. "/h"
    .. "\n" .. (semPreco > 0 and (semPreco .. " unidades sem preço no leilão ficaram fora da conta.") or explicacao), linhas
end
end
G.sessao = Sessao
do
  local daSessao = CreateFrame("Frame")
  pcall(daSessao.RegisterEvent, daSessao, "CHAT_MSG_LOOT")
  pcall(daSessao.RegisterEvent, daSessao, "UNIT_SPELLCAST_SUCCEEDED")
  daSessao:SetScript("OnEvent", function(_, evento, a, b, c) pcall(Sessao.aoEvento, evento, a, b, c) end)
end

-- ---- Lista de compras ----
-- GoblinomicsOpcoes.lista[item fabricado] = quantas fabricações. Soma os materiais de várias receitas numa compra
-- só, descontando o que já está nas bolsas e no banco, como a aba Lista do site.
local comprasDaLista = {}

local function aLista()
  if type(GoblinomicsOpcoes) ~= "table" then return {} end
  if type(GoblinomicsOpcoes.lista) ~= "table" then GoblinomicsOpcoes.lista = {} end
  return GoblinomicsOpcoes.lista
end

local function tamanhoDaLista()
  local n = 0
  for _ in pairs(aLista()) do n = n + 1 end
  return n
end

local function linhasDaLista()
  comprasDaLista = {}
  local lista, ids = aLista(), {}
  for id, vezes in pairs(lista) do
    if D.fab and D.fab[id] and type(vezes) == "number" and vezes >= 1 then ids[#ids + 1] = id end
  end
  table.sort(ids, function(a, b) return nome(a) < nome(b) end)
  if #ids == 0 then
    return "Lista vazia\nEm \"Receitas\", no alto, escolha uma receita e clique em \"Pôr a escolhida na lista\". Cada clique soma uma fabricação.", {}
  end
  local linhas, soma = {{titulo = "Receitas na lista"}}, {}
  for _, id in ipairs(ids) do
    local f, vezes, i = D.fab[id], lista[id], D.itens[id] or {}
    local feitos = vezes * (f.f or 1)
    for k = 1, #f.m, 2 do soma[f.m[k]] = (soma[f.m[k]] or 0) + f.m[k + 1] * vezes end
    local lucro = i.l and i.l * feitos
    linhas[#linhas + 1] = {id = id, naLista = true, k = {nome(id), lucro or -1e12, nil},
      esq = OURO .. vezes .. "x |r" .. nome(id) .. ((f.f or 1) > 1 and (CINZA .. " (faz " .. feitos .. ")|r") or ""),
      meio = lucro and ((lucro >= 0 and (VERDE .. "+" .. moeda(lucro)) or ("|cffff6060-" .. moeda(-lucro))) .. "|r") or (CINZA .. "sem preço|r"),
      dir = CINZA .. (f.p or "") .. "|r"}
  end
  local materiais = {}
  for id in pairs(soma) do materiais[#materiais + 1] = id end
  table.sort(materiais, function(a, b) return nome(a) < nome(b) end)
  linhas[#linhas + 1] = {titulo = "Materiais"}
  local custo, aComprar, semPreco = 0, 0, 0
  for _, id in ipairs(materiais) do
    local precisa = math.ceil(soma[id] - 0.001)
    local meu = tenho(id)
    local falta = math.max(0, precisa - meu)
    local preco, doNpc = precoDoMaterial(id)
    if falta > 0 then
      aComprar = aComprar + 1
      if preco then custo = custo + falta * preco else semPreco = semPreco + 1 end
      -- O que o vendedor NPC tem mais barato não vai para a lista do leilão.
      if not doNpc then comprasDaLista[#comprasDaLista + 1] = {nome = nome(id), q = falta} end
    end
    linhas[#linhas + 1] = {id = id, k = {nome(id), falta, nil}, esq = nome(id),
      meio = falta > 0 and (BRANCO .. falta .. "|r" .. CINZA .. " a comprar|r") or (VERDE .. "já tem|r"),
      dir = CINZA .. "precisa " .. precisa .. " · tem " .. meu
        .. (preco and (" · " .. moeda(preco) .. CINZA .. (doNpc and " no NPC" or "")) or " · sem preço") .. "|r"}
  end
  return B(#ids) .. (#ids == 1 and " receita" or " receitas") .. " na lista  ·  " .. B(aComprar) .. (aComprar == 1 and " material" or " materiais")
    .. " a comprar  ·  " .. B(redonda(custo))
    .. "\n" .. (semPreco > 0 and (semPreco .. " sem preço no leilão. ") or "")
    .. "O que você já tem é descontado. Para diminuir: \"Tirar uma da escolhida\".", linhas
end

local ABAS = {
  {chave = "resumo", rotulo = "Resumo", semOrdem = true,
  -- Com mais de 5 favoritos, o Resumo mostra 5; a seleção no alto abre o resto.
  seletores = function()
    local n = 0
    for _ in pairs(favoritos()) do n = n + 1 end
    if n <= FAVORITOS_NO_RESUMO then return {} end
    return {{rotulo = "Favoritos", opcoes = {
      {nome = "Os " .. FAVORITOS_NO_RESUMO .. " primeiros", ativo = not opcoes.todosOsFavoritos, escolher = function() opcoes.todosOsFavoritos = false end},
      {nome = "Todos (" .. n .. ")", ativo = opcoes.todosOsFavoritos and true or false, escolher = function() opcoes.todosOsFavoritos = true end}}}}
  end,
  montar = function()
    local linhas = {}
    local velhos = G.diasDosDados and G.diasDosDados()
    if velhos then
      linhas[#linhas + 1] = {titulo = "|cffff5050Atenção: preços de " .. velhos .. (velhos == 1 and " dia" or " dias") .. " atrás|r"}
      linhas[#linhas + 1] = {esq = "Os dados não chegaram. Rode o atualizar.bat da pasta do addon: se ele disser que já é o mais novo, é a coleta do site que parou; se não, rode o agendar.bat."}
      linhas[#linhas + 1] = {esq = "Depois, clique direito na moeda do minimapa para recarregar. Até lá, não confie nos números abaixo."}
    end
    local meus = linhasDosFavoritos()
    if #meus > 0 then
      local mostrados = opcoes.todosOsFavoritos and #meus or math.min(#meus, FAVORITOS_NO_RESUMO)
      linhas[#linhas + 1] = {titulo = "Seus favoritos" .. (mostrados < #meus and (" (" .. mostrados .. " de " .. #meus .. ")") or "")}
      for k = 1, mostrados do linhas[#linhas + 1] = meus[k] end
    end
    do
      -- caixas guardadas e saldo de Favor: uma linha de cada, que leva à aba (só quando há o que mostrar)
      -- só a contagem: a conta do enchimento fica para a aba Caixas
      local caixas, favorDasCaixas = 0, 0
      for id, c in pairs(D.caixas or {}) do
        local minhas = tenho(id)
        caixas, favorDasCaixas = caixas + minhas, favorDasCaixas + (c.f or 0) * minhas
      end
      local okSaldo, saldo = pcall(favorQueTenho)
      saldo = okSaldo and tonumber(saldo) or nil
      if caixas > 0 or (saldo and saldo > 0) then
        linhas[#linhas + 1] = {titulo = "Caixas e Favor"}
        if caixas > 0 then
          linhas[#linhas + 1] = {escolhivel = true, esq = BRANCO .. caixas .. "|r" .. (caixas == 1 and " caixa guardada" or " caixas guardadas"),
            meio = (favorDasCaixas or 0) > 0 and (OURO .. "rendem " .. favorDasCaixas .. " Favor|r") or "",
            dir = CINZA .. "clique: abre a aba Caixas|r", aoClicar = function() abaAtual, deslocamento = "caixas", 0 end}
        end
        if saldo and saldo > 0 then
          linhas[#linhas + 1] = {escolhivel = true, esq = BRANCO .. saldo .. "|r Merchant's Favor para gastar",
            meio = (caixas > 0 and (favorDasCaixas or 0) > 0) and (CINZA .. "com as caixas, |r" .. BRANCO .. (saldo + favorDasCaixas) .. "|r") or "",
            dir = CINZA .. "clique: abre a aba Favor|r", aoClicar = function() abaAtual, deslocamento = "favor", 0 end}
        end
      end
    end
    linhas[#linhas + 1] = {titulo = "Fabricar agora (receitas que este personagem sabe)"}
    local minhas = receitas(true)
    for k = 1, math.min(4, #minhas) do linhas[#linhas + 1] = linhaDeReceita(minhas[k]) end
    if #minhas == 0 then linhas[#linhas + 1] = {esq = CINZA .. "Nenhuma receita sua com lucro agora (ou o site ainda não leu este personagem).|r"} end
    linhas[#linhas + 1] = {titulo = "Pechinchas no leilão"}
    local n = 0
    for _, id in ipairs(D.ofertas or {}) do
      local linha = linhaDeOferta(id)
      if linha and n < 4 then linhas[#linhas + 1] = linha; n = n + 1 end
    end
    if n == 0 then linhas[#linhas + 1] = {esq = CINZA .. "Nenhuma pechincha agora.|r"} end
    -- Itens anunciados por menos do que o vendedor NPC paga: lucro na hora, por unidade.
    local aoNpc = {}
    for id, i in pairs(D.itens) do
      if i.n and i.m and i.n > i.m then aoNpc[#aoNpc + 1] = {id = id, i = i, ganho = i.nl or (i.n - i.m), duvida = i.h and i.h < i.n or false} end
    end
    if #aoNpc > 0 then
      -- Os de preço de NPC duvidoso (abaixo dele há 7 dias) ficam para a aba NPC, a menos que não haja outros.
      table.sort(aoNpc, function(a, b)
        if a.duvida ~= b.duvida then return b.duvida end
        if a.ganho ~= b.ganho then return a.ganho > b.ganho end
        return a.id < b.id
      end)
      linhas[#linhas + 1] = {titulo = "Comprar no leilão e vender ao NPC"}
      for k = 1, math.min(3, #aoNpc) do
        local x = aoNpc[k]
        linhas[#linhas + 1] = {id = x.id, esq = nome(x.id), meio = (x.duvida and OURO or VERDE) .. "+" .. moeda(x.ganho) .. "|r" .. CINZA .. " · " .. numero(x.i.nu or 1) .. " un." .. (x.duvida and " · a conferir" or "") .. "|r",
          dir = CINZA .. "leilão " .. moeda(x.i.m) .. CINZA .. " · NPC paga " .. moeda(x.i.n) .. "|r"}
      end
      linhas[#linhas + 1] = {escolhivel = true, esq = BRANCO .. #aoNpc .. "|r" .. (#aoNpc == 1 and " item abaixo do preço de NPC" or " itens abaixo do preço de NPC"),
        dir = CINZA .. "clique: abre a aba NPC|r", aoClicar = function() abaAtual, deslocamento = "npc", 0 end}
    end
    linhas[#linhas + 1] = {titulo = "Coleta: melhores mapas de ervas"}
    local ervas = mapasComAqui("e")
    for k = 1, math.min(3, #ervas) do linhas[#linhas + 1] = ervas[k] end
    return "O que vale fazer agora\nPara favoritar um item: estrela na linha, ou clique direito. Botão Ajuda, no alto: como usar cada aba.", linhas
  end},
  {chave = "leilao", rotulo = "Leilão", leilao = true, montar = function()
    return "", resultados()
  end, acao = {rotulo = "Buscar o escolhido no Auctionator", precisaDeEscolha = true, fazer = function()
    if not selecionada or not selecionada.id then
      dizer("clique primeiro num item da lista.")
      return
    end
    buscarNoAuctionator(selecionada.nome or nome(selecionada.id))
  end}},
  {chave = "ofertas", rotulo = "Ofertas", montar = function()
    local linhas = {}
    for _, id in ipairs(D.ofertas or {}) do
      local linha = linhaDeOferta(id)
      if linha then linhas[#linhas + 1] = linha end
    end
    return B(#linhas) .. (#linhas == 1 and " oferta" or " ofertas") .. " bem abaixo da média\n30% abaixo da média de 7 dias, com 10 ou mais vendas por dia. Anúncio não é venda: confira antes.", linhas
  end, colunas = {"Item", "Menor preço", "Média de 7 dias · vendas"}, acao = {rotulo = "Mandar tudo para o Auctionator", fazer = function(linhas)
    local termos = {}
    for _, l in ipairs(linhas) do if l.id then termos[#termos + 1] = {nome = nome(l.id)} end end
    listaNoAuctionator("Goblinomics: ofertas", termos)
  end}},
  -- Anunciado por menos do que um vendedor NPC paga: comprar e vender ao NPC dá lucro na hora. nu e nl
  -- (unidades abaixo do preço de NPC e lucro de comprá-las todas) vêm do site; sem eles, vale uma unidade.
  {chave = "npc", rotulo = "NPC", montar = function()
    -- "A conferir": a média de 7 dias também está abaixo do que o NPC pagaria. Diferença que dura a semana
    -- costuma ser preço de NPC errado no cadastro; esses ficam fora do total.
    local linhas, total, certos = {}, 0, 0
    for id, i in pairs(D.itens) do
      if i.n and i.m and i.n > i.m then
        local lucro, duvida = i.nl or (i.n - i.m), i.h and i.h < i.n
        linhas[#linhas + 1] = {id = id, esq = nome(id),
          meio = (duvida and OURO or VERDE) .. "+" .. moeda(lucro) .. "|r" .. CINZA .. " · " .. numero(i.nu or 1) .. " un." .. (duvida and " · a conferir" or "") .. "|r",
          dir = CINZA .. "leilão " .. moeda(i.m) .. CINZA .. " · NPC paga " .. moeda(i.n) .. "|r", k = {nil, lucro, i.n}, duvida = duvida and true or false}
        if not duvida then total, certos = total + lucro, certos + 1 end
      end
    end
    -- Os "a conferir" vão para o fim: o que está no alto é o que dá para confiar.
    table.sort(linhas, function(a, b)
      if a.duvida ~= b.duvida then return b.duvida end
      if a.k[2] ~= b.k[2] then return a.k[2] > b.k[2] end
      return a.id < b.id
    end)
    if #linhas == 0 then
      return "Nada abaixo do preço de NPC agora\nO que for anunciado por menos do que um vendedor paga aparece aqui.", linhas
    end
    return B(certos) .. (certos == 1 and " item" or " itens") .. " abaixo do preço de NPC · lucro total " .. redonda(total) ..
      (#linhas > certos and (" · " .. OURO .. (#linhas - certos) .. " a conferir|r") or "") ..
      "\nCompre no leilão e venda a um vendedor. \"A conferir\": compre 1 e veja quanto o NPC paga.", linhas
  end, colunas = {"Item", "Lucro total · unidades", "Leilão · NPC paga"}, acao = {rotulo = "Buscar o escolhido no Auctionator", precisaDeEscolha = true, fazer = function()
    if not selecionada or not selecionada.id then
      dizer("clique primeiro num item da lista.")
      return
    end
    buscarNoAuctionator(selecionada.nome or nome(selecionada.id))
  end}},
  {chave = "profissoes", rotulo = "Profissões", montar = function()
    if opcoes.verLista then return linhasDaLista() end
    if opcoes.verServicos then return G.linhasDosServicos() end
    local linhas = {}
    for _, r in ipairs(receitas(opcoes.soMinhas)) do linhas[#linhas + 1] = linhaDeReceita(r) end
    local quais = opcoes.soMinhas and ("só as que " .. (meuNome() ~= "" and meuNome() or "este personagem") .. " sabe") or "todas"
    return (opcoes.soMinhas and ("Receitas de " .. B(meuNome() ~= "" and meuNome() or "este personagem")) or B("Todas as receitas"))
      .. "  ·  " .. B(#linhas) .. " com lucro agora\nLucro por unidade, pelo menor entre o preço de agora e a média de 7 dias (" .. quais .. ").", linhas
  end, colunas = function()
    if opcoes.verLista then return {"Receita · material", "Lucro · a comprar", "Profissão · estoque e preço"} end
    if opcoes.verServicos then return {"Encantamento", "Materiais", "Quem da guilda sabe"} end
    return {"Receita", "Lucro por unidade", "Profissão · vendas"}
  end,
  -- Na lista de receitas: põe a escolhida na lista de compras. Na lista de compras: manda os materiais ao Auctionator.
  acao = {rotulo = function() return opcoes.verLista and "Mandar a lista ao Auctionator" or "Pôr a escolhida na lista" end,
    precisaDeEscolha = function() return not opcoes.verLista end,
    visivel = function() return not opcoes.verServicos end,
    fazer = function()
      if opcoes.verLista then
        if #comprasDaLista == 0 then
          dizer("nada para comprar no leilão: a lista está vazia ou você já tem os materiais.")
          return
        end
        listaNoAuctionator("Goblinomics: lista", comprasDaLista)
        return
      end
      if not selecionada or not selecionada.receita then
        dizer("clique primeiro numa receita da lista.")
        return
      end
      local id, lista = selecionada.id, aLista()
      lista[id] = (lista[id] or 0) + 1
      dizer(nome(id) .. " na lista de compras: " .. lista[id] .. (lista[id] == 1 and " fabricação" or " fabricações") .. ". \"Lista de compras\", no alto, mostra os materiais.")
      G.redesenharJanela()
    end},
  seletores = function()
    local grupos = {{rotulo = "Ver", opcoes = {
      {nome = "Receitas", ativo = not opcoes.verLista and not opcoes.verServicos, escolher = function() opcoes.verLista, opcoes.verServicos = false, false end},
      {nome = "Encantamentos da guilda", ativo = opcoes.verServicos and true or false, escolher = function() opcoes.verLista, opcoes.verServicos = false, true end},
      {nome = "Lista de compras (" .. tamanhoDaLista() .. ")", ativo = opcoes.verLista and true or false, escolher = function() opcoes.verLista, opcoes.verServicos = true, false end}}}}
    if not opcoes.verLista and not opcoes.verServicos then
      grupos[2] = {rotulo = "De quem", opcoes = {
        {nome = "As que eu sei", ativo = opcoes.soMinhas and true or false, escolher = function() opcoes.soMinhas = true end},
        {nome = "Todas", ativo = not opcoes.soMinhas, escolher = function() opcoes.soMinhas = false end}}}
    end
    return grupos
  end,
  alternar = {rotulo = function() return "Tirar uma da escolhida" end,
    visivel = function() return opcoes.verLista and true or false end,
    fazer = function()
      if not selecionada or not selecionada.naLista then
        dizer("clique primeiro numa receita da lista de compras.")
        return
      end
      local lista = aLista()
      lista[selecionada.id] = (lista[selecionada.id] or 1) > 1 and (lista[selecionada.id] - 1) or nil
    end}},
  {chave = "guia", rotulo = "Guia", semOrdem = true, montar = linhasDoGuia,
  colunas = {"Do nível ao nível · Fabricar", "A comprar", "Receita vem de"},
  seletores = function()
    local lista, profissoes = profissoesDoGuia(), {}
    -- a profissão aberta é a escolhida ou, sem escolha válida, a primeira (como em linhasDoGuia)
    local aberta = lista[1]
    for _, p in ipairs(lista) do if p == opcoes.guiaProf then aberta = p end end
    for _, p in ipairs(lista) do
      profissoes[#profissoes + 1] = {nome = D.guia[p].n, ativo = p == aberta, escolher = function() opcoes.guiaProf, guiaCalculado = p, nil end}
    end
    return {{rotulo = "Profissão", opcoes = profissoes},
      {rotulo = "Receitas de drop", opcoes = {
        {nome = "Fora", ativo = not opcoes.guiaComDrop, escolher = function() opcoes.guiaComDrop, guiaCalculado = false, nil end},
        {nome = "Dentro", ativo = opcoes.guiaComDrop and true or false, escolher = function() opcoes.guiaComDrop, guiaCalculado = true, nil end}}}}
  end,
  acao = {rotulo = "Materiais para o Auctionator", fazer = function()
    local g = D.guia and D.guia[opcoes.guiaProf]
    local titulo = "Goblinomics: " .. (g and g.n or "guia")
    if selecionada and selecionada.passo then
      local termos = comprasDoPasso(selecionada.passo)
      if #termos == 0 then dizer("este passo não pede compra: você já tem o material.") return end
      listaNoAuctionator(titulo .. " " .. selecionada.passo.de .. "-" .. selecionada.passo.ate, termos)
      return
    end
    if #comprasDoGuia == 0 then dizer("nada para comprar neste caminho.") return end
    listaNoAuctionator(titulo, comprasDoGuia)
  end}},
  {chave = "caixas", rotulo = "Caixas", montar = function()
    return linhasDasCaixas(opcoes.todasAsCaixas)
  end, colunas = {"Caixa · Merchant's Favor", "Custo para encher", "Enchimento mais barato"},
  seletores = function()
    return {{rotulo = "Mostrar", opcoes = {
      {nome = "As caixas que eu tenho", ativo = not opcoes.todasAsCaixas, escolher = function() opcoes.todasAsCaixas = false end},
      {nome = "Todos os tipos", ativo = opcoes.todasAsCaixas and true or false, escolher = function() opcoes.todasAsCaixas = true end}}}}
  end,
  acao = {rotulo = "Compras das minhas caixas para o Auctionator", fazer = function()
    if #comprasDasCaixas == 0 then
      dizer("nada para comprar: ou não há caixas nas bolsas e no banco, ou você já tem o que as enche.")
      return
    end
    listaNoAuctionator("Goblinomics: caixas", comprasDasCaixas)
  end}},
  {chave = "favor", rotulo = "Favor", montar = linhasDasRecompensas,
  colunas = {"O que o Favor compra", "Preço", "Lucro de fabricar × vendas"},
  seletores = function()
    return {{rotulo = "Profissões", opcoes = {
        {nome = "Todas", ativo = not opcoes.favorSoMinhas, escolher = function() opcoes.favorSoMinhas = false end},
        {nome = "Só as minhas", ativo = opcoes.favorSoMinhas and true or false, escolher = function() opcoes.favorSoMinhas = true end}}},
      {rotulo = "Ordem", opcoes = {
        {nome = "Por profissão", ativo = not opcoes.favorPorLucro, escolher = function() opcoes.favorPorLucro = false end},
        {nome = "Pelo que mais rende", ativo = opcoes.favorPorLucro and true or false, escolher = function() opcoes.favorPorLucro = true end}}}}
  end},
  {chave = "coleta", rotulo = "Coleta", montar = function()
    if opcoes.tipoDeColeta == "r" then return Rotas.linhasDasRotas() end
    if opcoes.tipoDeColeta == "s" then return Rotas.linhasDasSugestoes() end
    if opcoes.tipoDeColeta == "f" then return Sessao.linhas() end
    if opcoes.tipoDeColeta == "c" or opcoes.tipoDeColeta == "p" then
      local pesca = opcoes.tipoDeColeta == "p"
      local linhas = mapasComAqui(opcoes.tipoDeColeta)
      -- o que a base não cobre (itens e mapas novos do Forever) continua na tela, só pelo valor
      local cobertos, fora = {}, {}
      for _, z in ipairs(D.coleta or {}) do
        for _, id in ipairs(z[opcoes.tipoDeColeta] or {}) do cobertos[id] = true end
      end
      for _, id in ipairs((pesca and D.peixes or D.couros) or {}) do
        if not cobertos[id] then fora[#fora + 1] = id end
      end
      local aqui, comForever = zonaAtual(), false
      for _, z in ipairs(D.coleta or {}) do
        if z[opcoes.tipoDeColeta .. "f"] then comForever = true end
      end
      if #linhas == 0 then
        return B(pesca and "Peixes" or "Couros") .. "  ·  pelo valor\nSem a tabela de mapas nestes dados: aqui vai só o valor de cada unidade, já sem a taxa do leilão.",
          linhasDeValor(pesca and D.peixes or D.couros)
      end
      if #fora > 0 then
        linhas[#linhas + 1] = {titulo = "Sem mapa nas bases: só o valor"}
        for _, linha in ipairs(linhasDeValor(fora)) do linhas[#linhas + 1] = linha end
      end
      return B(pesca and "Peixes" or "Couros") .. "  ·  você está em " .. B(aqui ~= "" and aqui or "?") .. "  ·  " .. OURO .. (comForever and "base do Classic + observado no Forever|r" or "base do Classic|r")
        .. "\n" .. (pesca and "Mapas pelo valor médio de cada peixe fisgado. Chances do Classic, não conferidas no Forever."
          or "Mapas pelo valor médio de cada criatura esfolada. Chances do Classic; onde há medida, a do Forever."), linhas
    end
    local a = zonaAtual()
    return B(opcoes.tipoDeColeta == "m" and "Minérios" or "Ervas") .. "  ·  você está em " .. B(a ~= "" and a or "?")
      .. "\nValor médio do que nasce em cada mapa; não diz quanto se colhe. Ouro por hora: veja \"Rotas sugeridas\".", mapasComAqui(opcoes.tipoDeColeta)
  end, colunas = function()
    if opcoes.tipoDeColeta == "r" then return {"Rota · mapa", "Uma volta, sem raros", "Por hora · distância · tempo"} end
    if opcoes.tipoDeColeta == "f" then return {"O que foi medido · item", "Quantos · por unidade", "Resultado"} end
    if opcoes.tipoDeColeta == "s" then
      local evitando = Rotas.evitarInimigos().fracao > 0
      return {"Mapa · o que entra", evitando and "Inimigos · uma volta" or "Uma volta (estimada)", "Por hora · distância · tempo"}
    end
    if opcoes.tipoDeColeta == "c" or opcoes.tipoDeColeta == "p" then
      -- dados antigos, sem a tabela de mapas: a tela cai na lista pelo valor
      local comMapas = false
      for _, z in ipairs(D.coleta or {}) do if z[opcoes.tipoDeColeta] then comMapas = true break end end
      if not comMapas then return {"Item", "Valor (un.)", "Média de 7 dias · vendas"} end
      if opcoes.tipoDeColeta == "c" then return {"Mapa", "Por criatura esfolada", "O que mais rende lá"} end
      return {"Mapa · nível de pesca", "Por peixe fisgado", "O que mais rende lá"}
    end
    return {"Mapa", "Valor médio (un.)", "O que mais vale lá"}
  end,
  seletores = function()
    -- dois grupos: as tabelas de valor por mapa, e as ferramentas (rotas e sessão de farm), que fazem outra coisa
    local mapas, ferramentas = {{"e", "Ervas"}, {"m", "Minérios"}, {"c", "Couros"}, {"p", "Peixes"}}, {}
    if G.rotasDisponiveis and G.rotasDisponiveis() then ferramentas[#ferramentas + 1] = {"r", "Minhas rotas"} end
    if G.sugestoesDisponiveis and G.sugestoesDisponiveis() then ferramentas[#ferramentas + 1] = {"s", "Rotas sugeridas"} end
    ferramentas[#ferramentas + 1] = {"f", "Sessão de farm"}
    local function emOpcoes(tipos)
      local saida = {}
      for _, par in ipairs(tipos) do
        saida[#saida + 1] = {nome = par[2], ativo = opcoes.tipoDeColeta == par[1], escolher = function() opcoes.tipoDeColeta = par[1] end}
      end
      return saida
    end
    return {{rotulo = "Mapas", opcoes = emOpcoes(mapas)}, {rotulo = "Farm", opcoes = emOpcoes(ferramentas)}}
  end,
  -- Só nas rotas: quantas unidades um nó rende em média (o jogo não informa; fica guardado para a conta).
  -- Os botões dizem a ação; o estado de cada ajuste fica escrito na tela (linha de explicação e tela de ajustes).
  -- Nas rotas: abre os ajustes. Nas sugestões: cria no Routes a rota do mapa escolhido.
  acao = {rotulo = function()
      if opcoes.tipoDeColeta == "s" then return "Criar a rota do mapa escolhido no Routes" end
      if opcoes.tipoDeColeta == "f" then return Sessao.emAndamento() and "Encerrar a sessão" or "Iniciar a sessão de farm" end
      return "Ajustes das rotas"
    end,
    visivel = function()
      if opcoes.tipoDeColeta == "s" then return G.rotasDisponiveis and G.rotasDisponiveis() and true or false end
      return opcoes.tipoDeColeta == "r" or opcoes.tipoDeColeta == "f"
    end,
    precisaDeEscolha = function() return opcoes.tipoDeColeta == "s" end,
    fazer = function()
      if opcoes.tipoDeColeta == "f" then
        if Sessao.emAndamento() then
          Sessao.encerrar()
          dizer("sessão de farm encerrada. O resultado fica na Coleta, em \"Sessão de farm\".")
        elseif Sessao.iniciar() then
          dizer("sessão de farm iniciada. Vou anotando o que entrar nas bolsas e os nós colhidos.")
        end
        if G.remontarJanela then G.remontarJanela() end
        return
      end
      if opcoes.tipoDeColeta == "r" then
        G.abrirOculta("ajustes")
        return
      end
      if not selecionada or not selecionada.sugestao then
        dizer("clique primeiro num mapa da lista.")
        return
      end
      local s = selecionada.sugestao
      local ok, motivo = Rotas.criarRotaNoRoutes(s)
      if ok and motivo == "relevo" then
        dizer("criando a rota \"" .. s.nome .. "\" no Routes, na ordem do caminho a pé pelo relevo; aviso quando terminar.", "criando a rota de " .. s.zona .. " no Routes...")
      elseif ok then
        dizer("criando a rota \"" .. s.nome .. "\" no Routes. Ele agrupa e otimiza em segundo plano; aviso quando terminar.", "criando a rota de " .. s.zona .. " no Routes...")
      else
        dizer("não criei a rota: " .. tostring(motivo))
      end
    end},
  alternar = {rotulo = function() return "Ajustes das rotas" end,
    visivel = function() return opcoes.tipoDeColeta == "s" end,
    fazer = function() G.abrirOculta("ajustes") end}},
  {chave = "ajustes", rotulo = "Ajustes", oculta = true, semFiltro = true, semOrdem = true, montar = function() return Rotas.linhasDosAjustes() end,
  colunas = {"Ajuste", "Agora", "Opções"},
  acao = {rotulo = "Janela, avisos e site", fazer = function() G.abrirOculta("opcoes") end}},
  {chave = "ajuda", rotulo = "Ajuda", oculta = true, semFiltro = true, semOrdem = true, montar = function()
    return "Ajuda\nAjuda do Goblinomics " .. G.VERSAO .. ". Role a lista para ler tudo. O botão Voltar, no alto, fecha.", linhasDaAjuda()
  end, acao = {rotulo = "Novidades das versões", fazer = function() G.alternarJanela("novidades") end}},
  -- O que mudou em cada versão (D.novidades, da mais nova para a mais antiga): uma seção por versão.
  {chave = "novidades", rotulo = "Novidades", oculta = true, semOrdem = true, montar = function()
    local linhas = {}
    for _, versao in ipairs(D.novidades or {}) do
      linhas[#linhas + 1] = {titulo = "Versão " .. tostring(versao.v) .. (versao.v == G.VERSAO and "  ·  a que você está usando" or "") .. "  ·  " .. tostring(versao.d)}
      for _, mudanca in ipairs(versao) do linhas[#linhas + 1] = {esq = mudanca} end
    end
    local maisNova = D.novidades and D.novidades[1]
    return "Novidades  ·  você usa a " .. B(G.VERSAO) .. ((maisNova and maisNova.v ~= G.VERSAO) and ("  ·  a mais nova é a " .. B(maisNova.v)) or "")
      .. "\nO que mudou em cada versão, da mais nova para a mais antiga."
      .. ((maisNova and maisNova.v ~= G.VERSAO) and " Para a mais nova, feche e abra o jogo." or ""), linhas
  end, acao = {rotulo = "Voltar à ajuda", fazer = function() G.alternarJanela("ajuda") end}},
  {chave = "opcoes", rotulo = "Opções", oculta = true, painel = true, montar = function()
    return "Janela, avisos e site\nAs escolhas valem para todos os seus personagens. Aviso: " .. (G.AVISO_DE_USO or "sem suporte e sem garantia; uso por sua conta e risco."), {}
  end},
}

local function abaDe(chave)
  for _, a in ipairs(ABAS) do if a.chave == chave then return a end end
  return ABAS[1]
end

-- As abas da fileira; Ajuda e Ajustes abrem pelos botões do título, e as opções da janela, de dentro dos Ajustes.
local ABAS_VISIVEIS = {}
for _, a in ipairs(ABAS) do
  if not a.oculta then ABAS_VISIVEIS[#ABAS_VISIVEIS + 1] = a end
end

-- ---- Desenho ----
-- Duas aparências para a mesma janela. "jogo": a moldura, os botões e as abas padrão do próprio jogo.
-- "lisa": retângulos escuros com contorno dourado, no estilo do site; é também a reserva quando algum
-- modelo de moldura do jogo não existe neste cliente. A escolha fica em GoblinomicsOpcoes.pele.

local COR = {
  fundo = {0.04, 0.04, 0.05, 0.96}, faixa = {0.11, 0.095, 0.05, 1}, borda = {0.62, 0.50, 0.16, 1},
  linha = {1, 1, 1, 0.035}, realce = {1, 1, 1, 0.08}, escolhida = {1, 0.82, 0, 0.20},
  botao = {0.20, 0.16, 0.06, 1}, botaoAceso = {0.34, 0.27, 0.09, 1}, ouro = {1, 0.82, 0},
  apagado = {0.62, 0.62, 0.62}, trilho = {1, 1, 1, 0.06}, cursor = {0.62, 0.50, 0.16, 0.9},
}
local LARGURA = 720
-- Medidas que mudam com a aparência; preenchidas ao criar a janela.
local P = {}
local pele = "jogo"

local function retangulo(pai, camada, cor)
  local r = pai:CreateTexture(nil, camada)
  r:SetColorTexture(cor[1], cor[2], cor[3], cor[4] or 1)
  return r
end

-- Contorno de 1 pixel em volta do quadro.
local function contornar(quadro, cor)
  for _, lado in ipairs({{"TOPLEFT", "TOPRIGHT", true}, {"BOTTOMLEFT", "BOTTOMRIGHT", true},
                         {"TOPLEFT", "BOTTOMLEFT", false}, {"TOPRIGHT", "BOTTOMRIGHT", false}}) do
    local r = retangulo(quadro, "BORDER", cor)
    r:SetPoint(lado[1])
    r:SetPoint(lado[2])
    if lado[3] then r:SetHeight(1) else r:SetWidth(1) end
  end
end

local function texto(pai, fonte, cor)
  local t = pai:CreateFontString(nil, "OVERLAY", fonte or "GameFontHighlightSmall")
  if cor then t:SetTextColor(cor[1], cor[2], cor[3]) end
  t:SetJustifyH("LEFT")
  return t
end

-- Botão: o padrão do jogo na aparência "jogo"; liso com contorno dourado na outra.
local function botao(pai, rotulo, largura, aoClicar)
  local b
  if pele == "jogo" then
    b = CreateFrame("Button", nil, pai, "UIPanelButtonTemplate")
    b:SetSize(largura, 22)
    b:SetText(rotulo)
    b.SetRotulo = function(self, novo) self:SetText(novo) end
  else
    b = CreateFrame("Button", nil, pai)
    b:SetSize(largura, 24)
    b.fundo = retangulo(b, "BACKGROUND", COR.botao)
    b.fundo:SetAllPoints(b)
    contornar(b, COR.borda)
    b.rotulo = texto(b, "GameFontNormalSmall", COR.ouro)
    b.rotulo:SetPoint("CENTER")
    b.rotulo:SetText(rotulo)
    b.SetRotulo = function(self, novo) self.rotulo:SetText(novo) end
    b:SetScript("OnEnter", function(self) self.fundo:SetColorTexture(unpack(COR.botaoAceso)) end)
    b:SetScript("OnLeave", function(self) self.fundo:SetColorTexture(unpack(COR.botao)) end)
  end
  b:SetScript("OnClick", aoClicar)
  return b
end

local function desenharOpcoes()
  local o, op = janela.opcoes, GoblinomicsOpcoes
  -- o botão diz o que o clique faz; o estado fica ao lado do nome da opção
  local function mostra(b, ligado)
    b:SetRotulo(ligado and "Desligar" or "Ligar")
    b.titulo:SetText(b.nome .. ":  " .. (ligado and "|cff5fd35fligado|r" or "|cffd35f5fdesligado|r"))
  end
  mostra(o.dica, op.dica ~= false)
  mostra(o.aviso, op.aviso and true or false)
  mostra(o.vendedor, op.vendedor ~= false)
  o.pele:SetRotulo("Trocar")
  o.pele.titulo:SetText(o.pele.nome .. ":  |cffffd100" .. (op.pele == "lisa" and "lisa" or "do jogo") .. "|r")
end

local CABECALHOS = {{chave = "nome", rotulo = "Item"}, {chave = "nivel", rotulo = "Nível"}, {chave = "qtd", rotulo = "À venda"},
  {chave = "preco", rotulo = "Menor preço"}, {chave = "pct", rotulo = "x média"}}

local function desenharLeilao()
  local q = janela.leilao
  local lista = categorias()
  local maximo = math.max(0, #lista - LINHAS)
  if rolagemCat > maximo then rolagemCat = maximo end
  if rolagemCat < 0 then rolagemCat = 0 end
  for k = 1, LINHAS do
    local b, c = q.cats[k], lista[k + rolagemCat]
    b.dados = c
    if c then
      local ativa = c.c == F.classe and c.s == F.sub and c.e == F.encaixe
      b.rotulo:SetText((c.e and "        " or c.s and "    " or "") .. c.rotulo)
      if ativa then
        b.rotulo:SetTextColor(unpack(COR.ouro)); b.fundo:Show()
      else
        if c.s then b.rotulo:SetTextColor(unpack(COR.apagado)) else b.rotulo:SetTextColor(1, 1, 1) end
        b.fundo:Hide()
      end
      b:Show()
    else
      b:Hide()
    end
  end
  for k = 1, LINHAS do
    local linha, e = q.linhas[k], linhasDaAba[k + deslocamento]
    linha.dados = e
    if e then
      local textura = iconeDe(e.id)
      if textura then linha.icone:SetTexture(textura); linha.icone:Show() else linha.icone:Hide() end
      linha.nome:SetText((COR_DA_RARIDADE[e.raridade] or BRANCO) .. e.nome .. "|r")
      pintarEstrela(linha, false)
      linha.nivel:SetText(e.nivel > 0 and tostring(e.nivel) or "")
      linha.qtd:SetText(numero(e.qtd))
      linha.preco:SetText(moeda(e.preco))
      if e.pct then
        local pct = math.floor(e.pct + 0.5)
        linha.pct:SetText((pct <= -10 and VERDE or pct >= 10 and "|cffff6060" or CINZA) .. (pct > 0 and "+" or "") .. pct .. "%|r")
      else
        linha.pct:SetText(CINZA .. "-|r")
      end
      if (k + deslocamento) % 2 == 0 then linha.zebra:Show() else linha.zebra:Hide() end
      if e == selecionada then linha.fundo:Show() else linha.fundo:Hide() end
      linha:Show()
    else
      linha:Hide()
    end
  end
  for _, b in ipairs(q.cabecalhos) do
    local ativo = b.chave == F.ordem
    b.rotulo:SetText(b.texto .. (ativo and (F.sentido == 1 and " ^" or " v") or ""))
    if ativo then b.rotulo:SetTextColor(1, 1, 1) else b.rotulo:SetTextColor(unpack(COR.ouro)) end
  end
  q.raridade:SetRotulo(RARIDADES[F.raridade] or RARIDADES[0])
  if #linhasDaAba == 0 then q.vazio:Show() else q.vazio:Hide() end
end

local function desenhar()
  if not janela then return end
  local aba = abaDe(abaAtual)
  janela.marcarAbas()
  local titulos = type(aba.colunas) == "function" and aba.colunas() or aba.colunas
  local o = podeOrdenar and ordemDasAbas[abaAtual]
  for k = 1, 3 do
    janela.colunas[k]:SetText((titulos and titulos[k] or "") .. ((o and o.coluna == k) and (o.sentido == 1 and " ^" or " v") or ""))
  end
  local noLeilao = aba.leilao and janela.leilao ~= nil
  if janela.leilao then
    if noLeilao then janela.leilao:Show() else janela.leilao:Hide() end
  end
  if aba.painel then
    for k = 1, LINHAS do janela.linhas[k]:Hide() end
    janela.trilho:Hide(); janela.cursor:Hide()
    janela.pagina:SetText("Goblinomics " .. G.VERSAO)
    janela.acao:Hide(); janela.alternar:Hide()
    if janela.alternar2 then janela.alternar2:Hide() end
    janela.opcoes:Show()
    desenharOpcoes()
    return
  end
  janela.opcoes:Hide()
  local maximo = math.max(0, #linhasDaAba - LINHAS)
  if deslocamento > maximo then deslocamento = maximo end
  if deslocamento < 0 then deslocamento = 0 end
  for k = 1, LINHAS do
    local linha, dados = janela.linhas[k], linhasDaAba[k + deslocamento]
    -- Na aba Leilão quem mostra os resultados são as linhas dela.
    if noLeilao then dados = nil end
    linha.dados = dados
    if dados then
      local textura = dados.id and iconeDe(dados.id)
      if textura then linha.icone:SetTexture(textura); linha.icone:Show() else linha.icone:Hide() end
      -- Título de seção e linha só de texto ocupam a largura toda; as outras dividem com as colunas.
      local larga = dados.titulo or not (dados.meio or dados.dir)
      linha.esq:ClearAllPoints()
      linha.esq:SetPoint("LEFT", (dados.titulo or not dados.id) and 6 or 28, 0)
      linha.esq:SetWidth(larga and 660 or (dados.id and 280 or 302))
      linha.esq:SetText(dados.titulo and (OURO .. dados.titulo .. "|r") or (dados.esq or ""))
      pintarEstrela(linha, false)
      linha.meio:SetText(dados.meio or "")
      linha.dir:SetText(dados.dir or "")
      if dados.titulo then
        linha.zebra:Hide(); linha.regua:Show()
      else
        linha.regua:Hide()
        if (k + deslocamento) % 2 == 0 then linha.zebra:Show() else linha.zebra:Hide() end
      end
      if dados == selecionada then linha.fundo:Show() else linha.fundo:Hide() end
      linha:Show()
    else
      linha:Hide()
    end
  end
  -- Barra de rolagem: só aparece quando há mais linhas do que cabem.
  if maximo > 0 then
    local trilho = LINHAS * ALTURA
    local tamanho = math.max(24, trilho * LINHAS / #linhasDaAba)
    janela.cursor:SetHeight(tamanho)
    janela.cursor:ClearAllPoints()
    janela.cursor:SetPoint("TOPRIGHT", janela, "TOPRIGHT", -P.margem + 6, P.topo - (trilho - tamanho) * deslocamento / maximo)
    janela.trilho:Show(); janela.cursor:Show()
    janela.pagina:SetText(string.format("%d-%d de %d", deslocamento + 1, math.min(deslocamento + LINHAS, #linhasDaAba), #linhasDaAba))
  else
    janela.trilho:Hide(); janela.cursor:Hide()
    janela.pagina:SetText(noLeilao and (#linhasDaAba .. (#linhasDaAba == 1 and " item" or " itens")) or "")
  end
  if noLeilao then
    local ok, erro = pcall(desenharLeilao)
    if not ok and not janela.leilao.avisou then
      janela.leilao.avisou = true
      dizer("a aba Leilão falhou ao desenhar: " .. tostring(erro))
    end
  end
  if janela.vazio then
    local aba2 = aba
    if #linhasDaAba == 0 and not (aba2.leilao or aba2.painel) then
      janela.vazio:SetText(filtroAtual ~= "" and ("Nenhuma linha com \"" .. filtroAtual .. "\". Apague o filtro para ver tudo.")
        or "Nada para mostrar aqui agora.")
      janela.vazio:Show()
    else
      janela.vazio:Hide()
    end
  end
  -- Os botões do título mostram como voltar quando a Ajuda, os Ajustes ou as Opções estão abertos.
  if janela.botaoAjuda then janela.botaoAjuda:SetRotulo((abaAtual == "ajuda" or abaAtual == "novidades") and "Voltar" or "Ajuda") end
  if janela.botaoAjustes then janela.botaoAjustes:SetRotulo((abaAtual == "ajustes" or abaAtual == "opcoes") and "Voltar" or "Ajustes") end
  if aba.acao and (not aba.acao.visivel or aba.acao.visivel()) then
    local rotulo = aba.acao.rotulo
    janela.acao:SetRotulo(type(rotulo) == "function" and rotulo() or rotulo); janela.acao:Show()
    -- Botão que age sobre a linha escolhida fica apagado enquanto nada foi escolhido.
    local precisa = aba.acao.precisaDeEscolha
    if type(precisa) == "function" then precisa = precisa() end
    janela.acao:SetAlpha((precisa and not selecionada) and 0.45 or 1)
  else
    janela.acao:Hide()
  end
  if aba.alternar and (not aba.alternar.visivel or aba.alternar.visivel()) then
    janela.alternar:SetRotulo(aba.alternar.rotulo())
    -- Sem o botão de ação ao lado, o de alternar ocupa o canto.
    janela.alternar:ClearAllPoints()
    if aba.acao and (not aba.acao.visivel or aba.acao.visivel()) then janela.alternar:SetPoint("LEFT", janela.acao, "RIGHT", 8, 0) else janela.alternar:SetPoint("BOTTOMLEFT", P.margem, P.rodape) end
    janela.alternar:Show()
  else
    janela.alternar:Hide()
  end
  if aba.alternar2 and janela.alternar2 and (not aba.alternar2.visivel or aba.alternar2.visivel()) then
    janela.alternar2:SetRotulo(aba.alternar2.rotulo())
    janela.alternar2:Show()
  elseif janela.alternar2 then
    janela.alternar2:Hide()
  end
end

-- ---- Caixas de seleção ----
-- Onde a tela tem modos ou filtros (o que ver na Coleta, a profissão do Guia, "minhas ou todas"), as opções ficam
-- todas à vista numa fileira no alto, e a escolhida vem realçada: escolhe-se com um clique, sem botão que alterna.
-- Cada aba descreve as suas em aba.seletores(): {{rotulo = "Ver", opcoes = {{nome, ativo, escolher}, ...}}, ...}.
local function caixaDeSelecao(k)
  local c = janela.caixas[k]
  if c then return c end
  c = CreateFrame("Button", nil, janela)
  c:SetHeight(20)
  c.fundo = retangulo(c, "BACKGROUND", COR.botao)
  c.fundo:SetAllPoints(c)
  contornar(c, COR.borda)
  retangulo(c, "HIGHLIGHT", COR.realce):SetAllPoints(c)
  c.rotulo = texto(c, "GameFontHighlightSmall")
  c.rotulo:SetPoint("CENTER")
  c:SetScript("OnClick", function(self)
    if self.opcao and not self.opcao.ativo then
      self.opcao.escolher()
      deslocamento = 0
      G.remontarJanela()
    end
  end)
  janela.caixas[k] = c
  return c
end

local function larguraDoTexto(campo, escrito)
  campo:SetText(escrito)
  local medida = campo.GetStringWidth and campo:GetStringWidth()
  if type(medida) == "number" and medida > 0 then return math.ceil(medida) end
  return math.ceil(#semCores(escrito) * 6.2)
end

local function desenharSeletores()
  if not janela or not janela.caixas then return end
  local aba = abaDe(abaAtual)
  local ok, grupos = pcall(function() return aba.seletores and aba.seletores() or {} end)
  if not ok or type(grupos) ~= "table" then grupos = {} end
  -- mede tudo antes: se a fileira não couber com os nomes dos grupos, vai sem eles
  local disponivel, total, quantas = LARGURA - 2 * P.margem - 8, 0, 0
  local medidas = {}
  for g, grupo in ipairs(grupos) do
    local campo = janela.rotulosDeSelecao[g]
    if not campo then
      campo = texto(janela, "GameFontHighlightSmall", COR.apagado)
      janela.rotulosDeSelecao[g] = campo
    end
    medidas[g] = {rotulo = larguraDoTexto(campo, grupo.rotulo or "")}
    total = total + medidas[g].rotulo + 6 + (g > 1 and 14 or 0)
    for o, opcao in ipairs(grupo.opcoes or {}) do
      quantas = quantas + 1
      local c = caixaDeSelecao(quantas)
      medidas[g][o] = larguraDoTexto(c.rotulo, opcao.nome) + 16
      total = total + medidas[g][o] + 4
    end
  end
  local comRotulos = total <= disponivel
  local x, usada = P.margem + 4, 0
  for g, grupo in ipairs(grupos) do
    local campo = janela.rotulosDeSelecao[g]
    if g > 1 then x = x + 10 end
    if comRotulos and (grupo.rotulo or "") ~= "" then
      campo:ClearAllPoints()
      campo:SetPoint("TOPLEFT", x, P.topo + 73 - 4)
      campo:Show()
      x = x + medidas[g].rotulo + 6
    else
      campo:Hide()
    end
    for o, opcao in ipairs(grupo.opcoes or {}) do
      usada = usada + 1
      local c = caixaDeSelecao(usada)
      c.opcao = opcao
      c.rotulo:SetText(opcao.nome)
      c:SetWidth(medidas[g][o])
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", x, P.topo + 73)
      if opcao.ativo then
        c.fundo:SetColorTexture(COR.ouro[1], COR.ouro[2], COR.ouro[3], 0.30)
        c.rotulo:SetTextColor(COR.ouro[1], COR.ouro[2], COR.ouro[3])
      else
        c.fundo:SetColorTexture(COR.botao[1], COR.botao[2], COR.botao[3], COR.botao[4] or 1)
        c.rotulo:SetTextColor(0.82, 0.82, 0.82)
      end
      c:Show()
      x = x + medidas[g][o] + 4
    end
  end
  for g = #grupos + 1, #janela.rotulosDeSelecao do janela.rotulosDeSelecao[g]:Hide() end
  for k = usada + 1, #janela.caixas do janela.caixas[k]:Hide() end
end

local function montar()
  local aba = abaDe(abaAtual)
  local ok, cabecalho, linhas = pcall(aba.montar)
  if not ok then
    dizer("a aba " .. aba.rotulo .. " falhou: " .. tostring(cabecalho))
    cabecalho, linhas = "Esta aba deu erro; a mensagem está no chat.", {}
  end
  linhasCruas = linhas or {}
  local chave, resto = string.match(cabecalho or "", "^(.-)\n(.*)$")
  if not chave then chave, resto = "", cabecalho or "" end
  destaqueAtual, cabecalhoInteiro = chave, resto
  -- Com destaque, a explicação fica numa linha só, abaixo dele; sem destaque, usa as duas linhas.
  janela.destaque:SetText(chave)
  janela.cabecalho:ClearAllPoints()
  janela.cabecalho:SetPoint("TOPLEFT", P.margem + 4, P.topo + 50 - (chave ~= "" and 16 or 0))
  janela.cabecalho:SetHeight(chave ~= "" and 12 or 26)
  local curto, cortado = encurtar(resto, chave ~= "" and 104 or nil)
  janela.cabecalho:SetText(curto)
  janela.cabecalhoCortado = cortado
  janela.estado:SetText(textoDoEstado())
  local comFiltro = not (aba.leilao or aba.painel or aba.semFiltro)
  if janela.filtro then
    if comFiltro then janela.filtro:Show() else janela.filtro:Hide() end
  end
  podeOrdenar = not (aba.leilao or aba.painel or aba.semOrdem)
  linhasDaAba = ordenar(comFiltro and filtrar(linhasCruas) or linhasCruas)
  desenharSeletores()
  desenhar()
end

-- O cabeçalho inteiro da aba aberta (o da tela pode estar encurtado); usado pelo teste fora do jogo.
G.cabecalhoInteiro = function() return (destaqueAtual ~= "" and (semCores(destaqueAtual) .. " ") or "") .. cabecalhoInteiro end

-- Redesenha sem remontar: mantém a linha escolhida (o rótulo dos botões pode ter mudado).
G.redesenharJanela = function() desenharSeletores(); desenhar() end

G.remontarJanela = function()
  selecionada = nil
  montar()
end

local function trocarAba(chave)
  abaAtual, deslocamento, selecionada = chave, 0, nil
  -- O filtro por nome vale para a aba em que foi digitado.
  filtroAtual = ""
  if janela.filtro then janela.filtro:SetText("") end
  montar()
end

-- Ajuda, Ajustes e Opções abrem pelos botões do título; clicar de novo volta à aba em que se estava.
local abaAnterior = "resumo"
local function abrirOculta(chave)
  if abaAtual == chave then
    trocarAba(abaAnterior)
  else
    if not abaDe(abaAtual).oculta then abaAnterior = abaAtual end
    trocarAba(chave)
  end
end
G.abrirOculta = abrirOculta

local function criarLinha(k)
  local linha = CreateFrame("Button", nil, janela)
  linha:SetSize(LARGURA - 2 * P.margem - 10, ALTURA)
  linha:SetPoint("TOPLEFT", P.margem, P.topo - (k - 1) * ALTURA)
  linha.zebra = retangulo(linha, "BACKGROUND", COR.linha)
  linha.zebra:SetAllPoints(linha)
  linha.fundo = retangulo(linha, "BORDER", COR.escolhida)
  linha.fundo:SetAllPoints(linha)
  linha.fundo:Hide()
  -- Risco dourado sob os títulos de seção.
  linha.regua = retangulo(linha, "BORDER", {COR.borda[1], COR.borda[2], COR.borda[3], 0.5})
  linha.regua:SetPoint("BOTTOMLEFT")
  linha.regua:SetPoint("BOTTOMRIGHT")
  linha.regua:SetHeight(1)
  linha.regua:Hide()
  local realce = retangulo(linha, "HIGHLIGHT", COR.realce)
  realce:SetAllPoints(linha)
  linha.icone = linha:CreateTexture(nil, "ARTWORK")
  linha.icone:SetSize(18, 18)
  linha.icone:SetPoint("LEFT", 4, 0)
  -- Sem a moldura cinza que vem nos ícones do jogo.
  linha.icone:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  linha.esq = texto(linha, "GameFontHighlight")
  linha.esq:SetPoint("LEFT", 28, 0)
  linha.esq:SetWidth(280)
  linha.meio = texto(linha, "GameFontHighlight")
  linha.meio:SetPoint("LEFT", 312, 0)
  linha.meio:SetWidth(146)
  linha.meio:SetJustifyH("RIGHT")
  linha.dir = texto(linha, "GameFontHighlightSmall")
  linha.dir:SetPoint("LEFT", 474, 0)
  linha.dir:SetWidth(188)
  criarEstrela(linha, function()
    if abaAtual == "resumo" then G.remontarJanela() else desenhar() end
  end):SetPoint("RIGHT", -3, 0)
  for _, t in ipairs({linha.esq, linha.meio, linha.dir}) do
    if t.SetWordWrap then t:SetWordWrap(false) end
  end
  linha:SetScript("OnEnter", function(self)
    local dados = self.dados
    pintarEstrela(self, true)
    if not dados or (not dados.id and not dados.dica) then return end
    -- A dica fica ao lado da janela, no alto, para não cobrir o botão de fechar; sem espaço à direita, vai para a esquerda.
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    local direita, esquerda = janela:GetRight(), janela:GetLeft()
    local tela = UIParent and UIParent.GetRight and UIParent:GetRight()
    local escala = (janela.GetEffectiveScale and UIParent and UIParent.GetEffectiveScale and janela:GetEffectiveScale() and UIParent:GetEffectiveScale()
      and janela:GetEffectiveScale() / UIParent:GetEffectiveScale()) or 1
    GameTooltip:ClearAllPoints()
    if direita and esquerda and tela and tela - direita * escala < 330 and esquerda * escala > tela - direita * escala then
      GameTooltip:SetPoint("TOPRIGHT", janela, "TOPLEFT", -4, 0)
    else
      GameTooltip:SetPoint("TOPLEFT", janela, "TOPRIGHT", 4, 0)
    end
    -- Dicas largas (a conta de uma rota, por exemplo) não podem passar da borda da tela.
    if GameTooltip.SetClampedToScreen then GameTooltip:SetClampedToScreen(true) end
    if dados.dica then
      dados.dica(GameTooltip)
    else
      -- A dica do próprio item, que já traz as linhas do Goblinomics.
      local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. dados.id)
      if not ok then GameTooltip:AddLine(nome(dados.id)) end
    end
    GameTooltip:Show()
  end)
  linha:SetScript("OnLeave", function(self) GameTooltip:Hide(); pintarEstrela(self, mouseNaEstrela(self)) end)
  if linha.RegisterForClicks then linha:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  linha:SetScript("OnClick", function(self, botao)
    if self.dados and (self.dados.id or self.dados.escolhivel) then
      if botao == "RightButton" and not self.dados.id then return end
      if self.dados.aoClicar then
        self.dados.aoClicar()
        G.remontarJanela()
        return
      end
      if botao == "RightButton" then
        -- Clique direito: favorito. No Resumo a lista muda, então é remontada.
        alternarFavorito(self.dados.id)
        if abaAtual == "resumo" then G.remontarJanela() else desenhar() end
        return
      end
      -- Clicar de novo na escolhida desfaz a escolha.
      selecionada = (selecionada ~= self.dados) and self.dados or nil
      desenhar()
    end
  end)
  return linha
end

-- Caixa de texto: a padrão do jogo; se o modelo faltar, uma lisa.
local function caixa(pai, largura, letras, numerica)
  local ok, e = pcall(CreateFrame, "EditBox", nil, pai, "InputBoxTemplate")
  if not ok or not e then
    e = CreateFrame("EditBox", nil, pai)
    retangulo(e, "BACKGROUND", COR.botao):SetAllPoints(e)
    contornar(e, COR.borda)
    if e.SetTextInsets then e:SetTextInsets(4, 4, 0, 0) end
  end
  e:SetSize(largura, 20)
  e:SetAutoFocus(false)
  e:SetFontObject("GameFontHighlightSmall")
  e:SetMaxLetters(letras)
  if numerica and e.SetNumeric then e:SetNumeric(true) end
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return e
end

-- A aba Leilão: busca e filtros em cima, categorias à esquerda, resultados à direita.
local function criarLeilao()
  local largura = LARGURA - 2 * P.margem - 10
  local LATERAL, X = 150, 158
  local q = CreateFrame("Frame", nil, janela)
  q:SetPoint("TOPLEFT", P.margem, P.topo)
  q:SetSize(largura, LINHAS * ALTURA)

  local function refazer()
    deslocamento, selecionada = 0, nil
    if janela:IsShown() and abaAtual == "leilao" then montar() end
  end

  -- Linha de busca e filtros.
  local rotuloBusca = texto(q, "GameFontNormalSmall", COR.ouro)
  rotuloBusca:SetPoint("TOPLEFT", 2, 42)
  rotuloBusca:SetText("Buscar")
  q.busca = caixa(q, 164, 40)
  q.busca:SetPoint("TOPLEFT", 54, 46)
  q.busca:SetScript("OnTextChanged", function(self)
    F.texto = self:GetText() or ""
    refazer()
  end)
  local rotuloNivel = texto(q, "GameFontNormalSmall", COR.ouro)
  rotuloNivel:SetPoint("TOPLEFT", 234, 42)
  rotuloNivel:SetText("Nível")
  q.de = caixa(q, 28, 2, true)
  q.de:SetPoint("TOPLEFT", 276, 46)
  q.de:SetScript("OnTextChanged", function(self)
    local n = tonumber(self:GetText())
    F.de = (n and n > 0) and n or nil
    refazer()
  end)
  local rotuloAte = texto(q, "GameFontHighlightSmall", COR.apagado)
  rotuloAte:SetPoint("TOPLEFT", 310, 42)
  rotuloAte:SetText("a")
  q.ate = caixa(q, 28, 2, true)
  q.ate:SetPoint("TOPLEFT", 326, 46)
  q.ate:SetScript("OnTextChanged", function(self)
    local n = tonumber(self:GetText())
    F.ate = (n and n > 0) and n or nil
    refazer()
  end)
  q.raridade = botao(q, RARIDADES[0], 150, function()
    F.raridade = PROXIMA_RARIDADE[F.raridade] or 0
    refazer()
  end)
  q.raridade:SetPoint("TOPLEFT", 368, 47)
  local limpar = botao(q, "Limpar", 70, function()
    F.texto, F.classe, F.sub, F.encaixe, F.raridade, F.de, F.ate = "", nil, nil, nil, 0, nil, nil
    rolagemCat = 0
    q.busca:SetText(""); q.de:SetText(""); q.ate:SetText("")
    q.busca:ClearFocus(); q.de:ClearFocus(); q.ate:ClearFocus()
    refazer()
  end)
  limpar:SetPoint("LEFT", q.raridade, "RIGHT", 6, 0)

  -- Categorias, com rolagem própria.
  local lateral = CreateFrame("Frame", nil, q)
  lateral:SetPoint("TOPLEFT", 0, 0)
  lateral:SetSize(LATERAL, LINHAS * ALTURA)
  retangulo(lateral, "BACKGROUND", COR.linha):SetAllPoints(lateral)
  lateral:EnableMouseWheel(true)
  lateral:SetScript("OnMouseWheel", function(_, sentido)
    rolagemCat = rolagemCat - sentido * 3
    desenhar()
  end)
  q.cats = {}
  for k = 1, LINHAS do
    local b = CreateFrame("Button", nil, lateral)
    b:SetSize(LATERAL, ALTURA)
    b:SetPoint("TOPLEFT", 0, -(k - 1) * ALTURA)
    b.fundo = retangulo(b, "BORDER", COR.escolhida)
    b.fundo:SetAllPoints(b)
    b.fundo:Hide()
    retangulo(b, "HIGHLIGHT", COR.realce):SetAllPoints(b)
    b.rotulo = texto(b, "GameFontHighlightSmall")
    b.rotulo:SetPoint("LEFT", 6, 0)
    b.rotulo:SetWidth(LATERAL - 10)
    if b.rotulo.SetWordWrap then b.rotulo:SetWordWrap(false) end
    b:SetScript("OnClick", function(self)
      local c = self.dados
      if not c then return end
      -- Clicar de novo na categoria aberta (sem subcategoria escolhida) fecha-a.
      -- O mesmo vale para a subcategoria aberta sem encaixe escolhido.
      if c.c ~= nil and c.s == nil and F.classe == c.c and F.sub == nil then
        F.classe, F.sub, F.encaixe = nil, nil, nil
      elseif c.s ~= nil and c.e == nil and F.classe == c.c and F.sub == c.s and F.encaixe == nil then
        F.sub, F.encaixe = nil, nil
      else
        F.classe, F.sub, F.encaixe = c.c, c.s, c.e
      end
      refazer()
    end)
    q.cats[k] = b
  end

  -- Títulos das colunas: clicar ordena; clicar de novo inverte.
  local COLUNAS = {{28, 188, "LEFT"}, {236, 40, "CENTER"}, {280, 54, "RIGHT"}, {338, 104, "RIGHT"}, {446, 70, "RIGHT"}}
  q.cabecalhos = {}
  for k, c in ipairs(CABECALHOS) do
    local col = COLUNAS[k]
    local b = CreateFrame("Button", nil, q)
    b:SetSize(col[2], 16)
    b:SetPoint("TOPLEFT", X + col[1], 19)
    b.rotulo = texto(b, "GameFontNormalSmall", COR.ouro)
    b.rotulo:SetAllPoints(b)
    b.rotulo:SetJustifyH(col[3])
    b.chave, b.texto = c.chave, c.rotulo
    b:SetScript("OnClick", function(self)
      if F.ordem == self.chave then
        F.sentido = -F.sentido
      else
        -- Nome e variação começam do menor; nível, quantidade e preço também.
        F.ordem, F.sentido = self.chave, 1
      end
      refazer()
    end)
    q.cabecalhos[k] = b
  end

  -- Resultados.
  q.linhas = {}
  for k = 1, LINHAS do
    local linha = CreateFrame("Button", nil, q)
    linha:SetSize(largura - X, ALTURA)
    linha:SetPoint("TOPLEFT", X, -(k - 1) * ALTURA)
    linha.zebra = retangulo(linha, "BACKGROUND", COR.linha)
    linha.zebra:SetAllPoints(linha)
    linha.fundo = retangulo(linha, "BORDER", COR.escolhida)
    linha.fundo:SetAllPoints(linha)
    linha.fundo:Hide()
    retangulo(linha, "HIGHLIGHT", COR.realce):SetAllPoints(linha)
    linha.icone = linha:CreateTexture(nil, "ARTWORK")
    linha.icone:SetSize(18, 18)
    linha.icone:SetPoint("LEFT", 4, 0)
    linha.icone:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local campos = {"nome", "nivel", "qtd", "preco", "pct"}
    for n, campo in ipairs(campos) do
      local col = COLUNAS[n]
      local t = texto(linha, n == 1 and "GameFontHighlight" or "GameFontHighlightSmall")
      t:SetPoint("LEFT", col[1], 0)
      t:SetWidth(col[2])
      t:SetJustifyH(col[3])
      if t.SetWordWrap then t:SetWordWrap(false) end
      linha[campo] = t
    end
    criarEstrela(linha, function() desenhar() end):SetPoint("LEFT", 219, 0)
    linha:SetScript("OnEnter", function(self)
      if not self.dados then return end
      pintarEstrela(self, true)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.dados.id)
      if not ok then GameTooltip:AddLine(self.dados.nome) end
      GameTooltip:Show()
    end)
    linha:SetScript("OnLeave", function(self) GameTooltip:Hide(); pintarEstrela(self, mouseNaEstrela(self)) end)
    if linha.RegisterForClicks then linha:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    linha:SetScript("OnClick", function(self, botao)
      if self.dados then
        if botao == "RightButton" then
          alternarFavorito(self.dados.id)
        else
          selecionada = self.dados
        end
        desenhar()
      end
    end)
    q.linhas[k] = linha
  end
  q.vazio = texto(q, "GameFontHighlight", COR.apagado)
  q.vazio:SetPoint("TOPLEFT", X + 8, -8)
  q.vazio:SetText("Nenhum item à venda com esses filtros.")
  q.vazio:Hide()
  q:SetScript("OnHide", function()
    q.busca:ClearFocus(); q.de:ClearFocus(); q.ate:ClearFocus()
  end)
  q:Hide()
  return q
end

-- A aba Opções: o que antes era um painel à parte.
-- ---- Ponte com o site ----
-- O site guarda favoritos, lista e carteira no navegador e os exporta num código de texto ("GBX1:" + JSON em
-- base64). O addon lê esse código (por ora, os favoritos) e gera o dele, com os favoritos e as habilidades
-- lidas do jogo, para colar no site. Sem servidor e sem conta: é copiar e colar.
local MARCA_DO_CODIGO = "GBX1:"
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function paraBase64(s)
  local saida = {}
  for i = 1, #s, 3 do
    local a, b, c = string.byte(s, i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local c1, c2, c3, c4 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64
    saida[#saida + 1] = string.sub(B64, c1 + 1, c1 + 1) .. string.sub(B64, c2 + 1, c2 + 1)
      .. (b and string.sub(B64, c3 + 1, c3 + 1) or "=") .. (c and string.sub(B64, c4 + 1, c4 + 1) or "=")
  end
  return table.concat(saida)
end

local function deBase64(s)
  s = string.gsub(s, "[^%w%+/]", "")
  local saida = {}
  for i = 1, #s, 4 do
    local n, quantos = 0, 0
    for k = 0, 3 do
      local letra = string.sub(s, i + k, i + k)
      local v = letra ~= "" and string.find(B64, letra, 1, true)
      n = n * 64 + (v and v - 1 or 0)
      if v then quantos = quantos + 1 end
    end
    local a, b, c = math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256
    saida[#saida + 1] = (quantos >= 4 and string.char(a, b, c)) or (quantos == 3 and string.char(a, b))
      or (quantos == 2 and string.char(a)) or ""
  end
  return table.concat(saida)
end

-- Leitor de JSON, só o necessário para o código do site. Dá erro em texto malformado.
local function lerJSON(s)
  local p = 1
  local valor
  local function espaco() p = string.find(s, "%S", p) or (#s + 1) end
  local function texto()
    local partes = {}
    p = p + 1
    while true do
      local letra = string.sub(s, p, p)
      if letra == "" then error("texto sem fim") end
      if letra == '"' then p = p + 1; return table.concat(partes) end
      if letra == "\\" then
        local e = string.sub(s, p + 1, p + 1)
        if e == "u" then
          partes[#partes + 1] = "?"; p = p + 6
        else
          partes[#partes + 1] = (e == "n" and "\n") or (e == "t" and "\t") or e; p = p + 2
        end
      else
        local fim = string.find(s, '["\\]', p)
        if not fim then error("texto sem fim") end
        partes[#partes + 1] = string.sub(s, p, fim - 1); p = fim
      end
    end
  end
  function valor()
    espaco()
    local letra = string.sub(s, p, p)
    if letra == "{" then
      local t = {}
      p = p + 1; espaco()
      if string.sub(s, p, p) == "}" then p = p + 1; return t end
      while true do
        espaco()
        if string.sub(s, p, p) ~= '"' then error("chave") end
        local chave = texto()
        espaco()
        if string.sub(s, p, p) ~= ":" then error("dois-pontos") end
        p = p + 1
        t[chave] = valor()
        espaco()
        local d = string.sub(s, p, p); p = p + 1
        if d == "}" then return t elseif d ~= "," then error("objeto") end
      end
    elseif letra == "[" then
      local t = {}
      p = p + 1; espaco()
      if string.sub(s, p, p) == "]" then p = p + 1; return t end
      while true do
        t[#t + 1] = valor()
        espaco()
        local d = string.sub(s, p, p); p = p + 1
        if d == "]" then return t elseif d ~= "," then error("lista") end
      end
    elseif letra == '"' then
      return texto()
    elseif string.sub(s, p, p + 3) == "true" then p = p + 4; return true
    elseif string.sub(s, p, p + 4) == "false" then p = p + 5; return false
    elseif string.sub(s, p, p + 3) == "null" then p = p + 4; return nil
    end
    local numero = string.match(s, "^-?[%d%.eE%+%-]+", p)
    if not numero or not tonumber(numero) then error("valor") end
    p = p + #numero
    return tonumber(numero)
  end
  return valor()
end

-- Do jogo para o site: favoritos, habilidades lidas do jogo e a lista de compras (por receita, como a da página),
-- no formato que o site lê. Sem o campo da carteira, o site não mexe na dele.
local function codigoParaOSite()
  local ids = {}
  for id in pairs(favoritos()) do ids[#ids + 1] = string.format("%d", id) end
  table.sort(ids, function(a, b) return tonumber(a) < tonumber(b) end)
  local habilidades = {}
  for id in pairs(D.guia or {}) do
    local nivel, _, fonte = minhaHabilidade(id)
    if nivel and fonte == "jogo" then habilidades[#habilidades + 1] = string.format('"%d":%d', id, nivel) end
  end
  table.sort(habilidades)
  local naLista = {}
  for item, vezes in pairs(aLista()) do
    local f = D.fab and D.fab[item]
    if f and f.r and type(vezes) == "number" and vezes >= 1 then naLista[#naLista + 1] = string.format('"%d":%d', f.r, vezes) end
  end
  table.sort(naLista)
  local json = '{"origem":"jogo","favoritos":[' .. table.concat(ids, ",") .. '],"habilidade":{' .. table.concat(habilidades, ",")
    .. '},"lista":{' .. table.concat(naLista, ",") .. "}}"
  return MARCA_DO_CODIGO .. paraBase64(json), #ids, #habilidades, #naLista
end

-- Do site para o jogo: troca os favoritos e a lista de compras do addon pelos do código (a carteira é só do
-- site). Devolve quantos favoritos e quantas receitas vieram, ou nil e o motivo.
local function usarCodigoDoSite(codigo)
  codigo = string.gsub(codigo or "", "%s", "")
  if string.sub(codigo, 1, #MARCA_DO_CODIGO) ~= MARCA_DO_CODIGO then return nil, "Esse código não é do Goblinomics." end
  local ok, dados = pcall(function() return lerJSON(deBase64(string.sub(codigo, #MARCA_DO_CODIGO + 1))) end)
  if not ok or type(dados) ~= "table" then return nil, "Não consegui ler esse código. Copie de novo no site." end
  if type(dados.favoritos) ~= "table" then return nil, "Esse código não traz favoritos." end
  if #dados.favoritos == 0 and (type(dados.lista) ~= "table" or next(dados.lista) == nil) then
    return nil, "Esse código veio vazio (sem favoritos e sem lista de compras). Nada foi trocado."
  end
  local velhos, novos, n = favoritos(), {}, 0
  for _, id in ipairs(dados.favoritos) do
    if type(id) == "number" and id > 0 and id == math.floor(id) then
      id = math.floor(id)
      local i = D.itens[id]
      novos[id] = velhos[id] or {p = i and i.m or nil, t = agora()}
      n = n + 1
    end
  end
  GoblinomicsOpcoes.favoritos = novos
  local receitasVindas = 0
  if type(dados.lista) == "table" then
    -- A lista da página é por receita; a do addon, pelo item fabricado.
    local itemDaReceita = {}
    for item, f in pairs(D.fab or {}) do if f.r then itemDaReceita[f.r] = item end end
    local lista = {}
    for receita, vezes in pairs(dados.lista) do
      local item = itemDaReceita[tonumber(receita) or -1]
      if item and type(vezes) == "number" and vezes >= 1 then
        lista[item] = math.floor(vezes)
        receitasVindas = receitasVindas + 1
      end
    end
    GoblinomicsOpcoes.lista = lista
  end
  return n, receitasVindas
end
G.codigoParaOSite, G.usarCodigoDoSite = codigoParaOSite, usarCodigoDoSite

local function criarOpcoes()
  local o = CreateFrame("Frame", nil, janela)
  o:SetPoint("TOPLEFT", P.margem + 4, P.topo + 12)
  o:SetSize(LARGURA - 2 * P.margem - 8, LINHAS * ALTURA + 12)
  local function opcao(k, rotuloDoBotao, titulo, explicacao, aoClicar)
    local b = botao(o, rotuloDoBotao, 110, function() aoClicar(); desenharOpcoes() end)
    b:SetPoint("TOPLEFT", 0, -(k - 1) * 36)
    local t = texto(o, "GameFontHighlight")
    t:SetPoint("LEFT", b, "RIGHT", 12, 6)
    t:SetText(titulo)
    b.titulo, b.nome = t, titulo
    local e = texto(o, "GameFontHighlightSmall", COR.apagado)
    e:SetPoint("LEFT", b, "RIGHT", 12, -7)
    e:SetText(explicacao)
    return b
  end
  o.dica = opcao(1, "", "Dados na dica do item", "As linhas do Goblinomics ao passar o mouse num item.",
    function() GoblinomicsOpcoes.dica = GoblinomicsOpcoes.dica == false end)
  o.aviso = opcao(2, "", "Aviso de preços velhos", "O botão no alto da tela quando os preços carregados passam de 1h15.",
    function() if G.alternarAviso then G.alternarAviso() end end)
  o.vendedor = opcao(3, "", "Aviso no vendedor", "Ao abrir um vendedor NPC, lista no chat o que ele vende que rende no leilão.",
    function() GoblinomicsOpcoes.vendedor = GoblinomicsOpcoes.vendedor == false end)
  o.pele = opcao(4, "", "Aparência da janela", "Do jogo: moldura e botões padrão. Lisa: escura e dourada, como o site. Vale ao recarregar.",
    function() GoblinomicsOpcoes.pele = GoblinomicsOpcoes.pele == "lisa" and "jogo" or "lisa" end)
  opcao(5, "Diagnóstico", "O que este cliente do jogo oferece", "Para enviar ao desenvolvedor quando algo não funcionar.", function()
    if o.textoDiag:IsShown() then
      o.textoDiag:Hide()
    else
      o.textoDiag:SetText(G.diagnostico and G.diagnostico() or "indisponível")
      o.textoDiag:Show()
    end
  end)
  opcao(6, "Site e jogo", "Favoritos, lista e habilidades entre o site e o jogo",
    "Abre a caixa de código: gerar o do jogo para colar no site, ou usar um código gerado no site.", function()
    if o.ponte:IsShown() then o.ponte:Hide() else o.ponte:Show() end
  end)
  o.ponte = CreateFrame("Frame", nil, o)
  o.ponte:SetPoint("TOPLEFT", 0, -6 * 36 + 2)
  o.ponte:SetSize(LARGURA - 2 * P.margem - 8, 44)
  o.codigo = caixa(o.ponte, 396, 0)
  o.codigo:SetPoint("TOPLEFT", 6, 0)
  o.avisoPonte = texto(o.ponte, "GameFontHighlightSmall", COR.apagado)
  o.avisoPonte:SetPoint("TOPLEFT", 0, -24)
  o.avisoPonte:SetWidth(LARGURA - 2 * P.margem - 8)
  o.avisoPonte:SetText("No site, o código fica na aba Lista, quadro \"Outro aparelho\".")
  o.gerarCodigo = botao(o.ponte, "Gerar o do jogo", 120, function()
    local codigo, nFavoritos, nHabilidades, nLista = codigoParaOSite()
    o.codigo:SetText(codigo)
    o.codigo:SetFocus()
    if o.codigo.HighlightText then o.codigo:HighlightText() end
    o.avisoPonte:SetText(nFavoritos .. " favoritos, " .. nHabilidades .. " habilidades e " .. nLista
      .. " receitas da lista. Ctrl+C e, no site, cole em \"Outro aparelho\" e \"Usar este código\".")
  end)
  o.gerarCodigo:SetPoint("LEFT", o.codigo, "RIGHT", 8, 0)
  o.usarCodigo = botao(o.ponte, "Usar o do site", 120, function()
    local n, outro = usarCodigoDoSite(o.codigo:GetText())
    o.codigo:ClearFocus()
    o.avisoPonte:SetText(n and ("Favoritos e lista de compras do jogo trocados pelos do código: " .. n .. " favoritos trazidos do site e " .. outro .. " receitas na lista de compras.") or outro)
  end)
  o.usarCodigo:SetPoint("LEFT", o.gerarCodigo, "RIGHT", 6, 0)
  o.ponte:Hide()
  o.textoDiag = texto(o, "GameFontHighlightSmall")
  o.textoDiag:SetPoint("TOPLEFT", 0, -6 * 36 - 48)
  o.textoDiag:SetWidth(LARGURA - 2 * P.margem - 8)
  if o.textoDiag.SetWordWrap then o.textoDiag:SetWordWrap(true) end
  o.textoDiag:Hide()
  o:Hide()
  return o
end

-- Tamanho: a janela inteira aumenta ou diminui (escala), mantendo o canto de cima à esquerda no lugar.
-- A escolha fica em GoblinomicsOpcoes.escala.
local ESCALA_MIN, ESCALA_MAX = 0.6, 1.8

local function aplicarEscala(escala, esquerda, topo)
  escala = math.max(ESCALA_MIN, math.min(ESCALA_MAX, escala))
  GoblinomicsOpcoes.escala = escala
  janela:SetScale(escala)
  -- esquerda e topo vêm em unidades da tela; a âncora da janela é medida na escala dela.
  if esquerda and topo then
    janela:ClearAllPoints()
    janela:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", esquerda / escala, topo / escala)
  end
end

local function criarAlca()
  local salva = tonumber(GoblinomicsOpcoes.escala)
  if salva and salva ~= 1 then janela:SetScale(math.max(ESCALA_MIN, math.min(ESCALA_MAX, salva))) end
  local alca = CreateFrame("Button", nil, janela)
  alca:SetSize(16, 16)
  alca:SetPoint("BOTTOMRIGHT", -3, 3)
  alca:SetFrameLevel((janela:GetFrameLevel() or 1) + 20)
  alca:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  alca:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  alca:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  alca:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local function soltar(self) self:SetScript("OnUpdate", nil) end
  alca:SetScript("OnMouseDown", function(self, qual)
    local escala = janela:GetScale() or 1
    local esquerda, topo = (janela:GetLeft() or 0) * escala, (janela:GetTop() or 0) * escala
    if qual == "RightButton" then
      aplicarEscala(1, esquerda, topo)
      return
    end
    -- O cursor vem em pixels da tela; a largura da janela, em unidades da interface.
    local tela = UIParent:GetEffectiveScale() or 1
    local inicio = GetCursorPosition()
    self:SetScript("OnUpdate", function()
      local agora = GetCursorPosition()
      aplicarEscala(escala + (agora - inicio) / (LARGURA * tela), esquerda, topo)
    end)
  end)
  alca:SetScript("OnMouseUp", soltar)
  alca:SetScript("OnHide", soltar)
  alca:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Tamanho da janela")
    GameTooltip:AddLine("Arraste para aumentar ou diminuir.", 1, 1, 1)
    GameTooltip:AddLine("Clique direito: tamanho normal.", 1, 1, 1)
    GameTooltip:Show()
  end)
  alca:SetScript("OnLeave", function() GameTooltip:Hide() end)
  janela.alca = alca
end

-- O que as duas aparências têm em comum: comportamento da janela, textos, linhas, opções e rodapé.
local function criarConteudo()
  janela:SetFrameStrata("MEDIUM")
  if janela.SetToplevel then janela:SetToplevel(true) end
  janela:EnableMouse(true)
  janela:SetMovable(true)
  janela:RegisterForDrag("LeftButton")
  janela:SetScript("OnDragStart", janela.StartMoving)
  janela:SetScript("OnDragStop", janela.StopMovingOrSizing)
  janela:SetClampedToScreen(true)
  _G["GoblinomicsJanela"] = janela
  if UISpecialFrames then table.insert(UISpecialFrames, "GoblinomicsJanela") end
  janela:EnableMouseWheel(true)
  janela:SetScript("OnMouseWheel", function(_, sentido)
    deslocamento = deslocamento - sentido * 3
    desenhar()
    -- A linha sob o mouse mudou de item: a dica aberta era do item anterior.
    GameTooltip:Hide()
    local listas = {janela.linhas, janela.leilao and janela.leilao.linhas}
    for _, lista in pairs(listas) do
      for _, linha in ipairs(lista) do
        if linha:IsShown() and linha.IsMouseOver and linha:IsMouseOver() then
          local aoEntrar = linha:GetScript("OnEnter")
          if aoEntrar then aoEntrar(linha) end
        end
      end
    end
  end)

  janela.cabecalho = texto(janela, "GameFontHighlightSmall", COR.apagado)
  janela.cabecalho:SetPoint("TOPLEFT", P.margem + 4, P.topo + 50)
  janela.cabecalho:SetWidth(LARGURA - 2 * P.margem - 8 - 150)
  janela.cabecalho:SetHeight(26)
  janela.cabecalho:SetJustifyV("TOP")
  if janela.cabecalho.SetWordWrap then janela.cabecalho:SetWordWrap(true) end
  janela.destaque = texto(janela, "GameFontNormal", COR.ouro)
  janela.destaque:SetPoint("TOPLEFT", P.margem + 4, P.topo + 51)
  janela.destaque:SetWidth(LARGURA - 2 * P.margem - 8 - 150)
  janela.destaque:SetHeight(14)
  janela.destaque:SetJustifyH("LEFT")
  if janela.destaque.SetWordWrap then janela.destaque:SetWordWrap(false) end
  -- Sobre o cabeçalho: com o texto cortado, o mouse mostra o texto inteiro.
  local sobreOCabecalho = CreateFrame("Button", nil, janela)
  sobreOCabecalho:SetPoint("TOPLEFT", P.margem + 4, P.topo + 50)
  sobreOCabecalho:SetSize(LARGURA - 2 * P.margem - 8 - 150, 26)
  sobreOCabecalho:SetScript("OnEnter", function(self)
    if not janela.cabecalhoCortado then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    if destaqueAtual ~= "" then GameTooltip:AddLine(destaqueAtual, 1, 0.82, 0, true) end
    GameTooltip:AddLine(cabecalhoInteiro, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  sobreOCabecalho:SetScript("OnLeave", function() GameTooltip:Hide() end)
  janela.sobreOCabecalho = sobreOCabecalho
  -- Filtro por nome, à direita do cabeçalho.
  local filtro = caixa(janela, 132, 30)
  filtro:SetPoint("TOPRIGHT", -P.margem - 8, P.topo + 50)
  filtro.dica = texto(filtro, "GameFontHighlightSmall", COR.apagado)
  filtro.dica:SetPoint("LEFT", 6, 0)
  filtro.dica:SetText("filtrar por nome")
  filtro:SetScript("OnTextChanged", function(self)
    local digitado = string.lower(self:GetText() or "")
    if digitado == "" then self.dica:Show() else self.dica:Hide() end
    if digitado ~= filtroAtual then
      filtroAtual = digitado
      deslocamento, selecionada = 0, nil
      linhasDaAba = ordenar(filtrar(linhasCruas))
      desenhar()
    end
  end)
  janela.filtro = filtro
  -- Títulos das colunas, alinhados com as das linhas.
  janela.colunas, janela.titulosClicaveis = {}, {}
  janela.caixas, janela.rotulosDeSelecao = {}, {}
  for k, c in ipairs({{28, 280, "LEFT"}, {312, 146, "RIGHT"}, {474, 200, "LEFT"}}) do
    local t = texto(janela, "GameFontNormalSmall", COR.ouro)
    t:SetPoint("TOPLEFT", P.margem + c[1], P.topo + 17)
    t:SetWidth(c[2])
    t:SetJustifyH(c[3])
    janela.colunas[k] = t
    -- Clicar no título ordena por essa coluna.
    local sobre = CreateFrame("Button", nil, janela)
    sobre:SetPoint("TOPLEFT", P.margem + c[1], P.topo + 19)
    sobre:SetSize(c[2], 16)
    sobre:SetScript("OnClick", function()
      if not podeOrdenar then return end
      local o = ordemDasAbas[abaAtual]
      if not o or o.coluna ~= k then
        ordemDasAbas[abaAtual] = {coluna = k, sentido = (k == 1) and 1 or -1}   -- nomes de A a Z; números do maior
      elseif o.sentido == ((k == 1) and 1 or -1) then
        o.sentido = -o.sentido
      else
        ordemDasAbas[abaAtual] = nil
      end
      deslocamento, selecionada = 0, nil
      linhasDaAba = ordenar(filtrar(linhasCruas))
      desenhar()
    end)
    sobre:SetScript("OnEnter", function(self)
      if not podeOrdenar then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine("Clique para ordenar por esta coluna", 1, 1, 1)
      GameTooltip:Show()
    end)
    sobre:SetScript("OnLeave", function() GameTooltip:Hide() end)
    janela.titulosClicaveis[k] = sobre
  end
  janela.linhas = {}
  for k = 1, LINHAS do janela.linhas[k] = criarLinha(k) end
  -- Mensagem no meio da lista quando não há linha a mostrar.
  janela.vazio = texto(janela, "GameFontHighlight", COR.apagado)
  janela.vazio:SetPoint("TOP", janela, "TOPLEFT", LARGURA / 2, P.topo - 60)
  janela.vazio:SetWidth(LARGURA - 2 * P.margem - 80)
  janela.vazio:Hide()
  janela.trilho = retangulo(janela, "BORDER", COR.trilho)
  janela.trilho:SetPoint("TOPRIGHT", -P.margem + 6, P.topo)
  janela.trilho:SetSize(4, LINHAS * ALTURA)
  janela.cursor = retangulo(janela, "ARTWORK", COR.cursor)
  janela.cursor:SetWidth(4)
  janela.opcoes = criarOpcoes()
  -- Se a aba Leilão não puder ser montada neste cliente, as outras abas continuam.
  local feita, leilao = pcall(criarLeilao)
  if feita then
    janela.leilao = leilao
  else
    dizer("a aba Leilão não pôde ser montada: " .. tostring(leilao))
  end

  janela.pagina = texto(janela, "GameFontHighlightSmall", COR.apagado)
  janela.pagina:SetPoint("BOTTOMRIGHT", -P.margem - 18, P.rodape + 6)
  janela.acao = botao(janela, "", 290, function()
    local aba = abaDe(abaAtual)
    if aba.acao then
      local ok, erro = pcall(aba.acao.fazer, linhasDaAba)
      if not ok then dizer("não deu certo: " .. tostring(erro)) end
    end
  end)
  janela.acao:SetPoint("BOTTOMLEFT", P.margem, P.rodape)
  janela.alternar = botao(janela, "", 150, function()
    local aba = abaDe(abaAtual)
    if aba.alternar then
      aba.alternar.fazer()
      deslocamento, selecionada = 0, nil
      montar()
    end
  end)
  janela.alternar:SetPoint("LEFT", janela.acao, "RIGHT", 8, 0)
  -- Segundo botão de alternar, para as abas com duas escolhas (Guia).
  janela.alternar2 = botao(janela, "", 110, function()
    local aba = abaDe(abaAtual)
    if aba.alternar2 then
      aba.alternar2.fazer()
      deslocamento, selecionada = 0, nil
      montar()
    end
  end)
  janela.alternar2:SetPoint("LEFT", janela.alternar, "RIGHT", 8, 0)
  janela.alternar2:Hide()
  local feita, erro = pcall(criarAlca)
  if not feita then dizer("a alça de tamanho não pôde ser montada: " .. tostring(erro)) end
  janela:Hide()
end

-- ---- Aparência "jogo": moldura, botões e abas padrão do cliente ----

local function criarNoEstiloDoJogo()
  pele = "jogo"
  local modelo
  for _, tentativa in ipairs({"ButtonFrameTemplate", "BasicFrameTemplateWithInset", "BasicFrameTemplate"}) do
    local ok, quadro = pcall(CreateFrame, "Frame", "GoblinomicsJanela", UIParent, tentativa)
    if ok and quadro then janela, modelo = quadro, tentativa; break end
  end
  if not janela then error("nenhum modelo de moldura do jogo existe neste cliente") end
  local comRetrato = modelo == "ButtonFrameTemplate"
  -- Com a barra de botões do modelo, o quadro interno termina 26 pixels acima do fundo: é onde ficam os nossos.
  P = {margem = 10, topo = comRetrato and -136 or -128, rodape = 4}
  janela:SetSize(LARGURA, -P.topo + LINHAS * ALTURA + 34)
  janela:SetPoint("CENTER", UIParent, "CENTER", 0, 30)

  -- Título e, quando o modelo tem o círculo do retrato, a moeda dentro dele.
  local titulo = "Goblinomics"
  if janela.SetTitle then
    pcall(janela.SetTitle, janela, titulo)
  else
    local t = janela.TitleText or (janela.TitleContainer and janela.TitleContainer.TitleText)
    if t and t.SetText then t:SetText(titulo) end
  end
  if comRetrato then
    local posto = janela.SetPortraitToAsset and pcall(janela.SetPortraitToAsset, janela, G.ICONE)
    if not posto then
      local retrato = (janela.PortraitContainer and janela.PortraitContainer.portrait) or janela.portrait or janela.Portrait
      if retrato and retrato.SetTexture then retrato:SetTexture(G.ICONE) end
    end
  end

  janela.estado = texto(janela, "GameFontHighlightSmall")
  janela.estado:SetPoint("TOPLEFT", comRetrato and 66 or 14, -36)
  local atualizar = botao(janela, "Atualizar preços", 118, function() G.recarregar() end)
  atualizar:SetPoint("TOPRIGHT", -10, -30)
  janela.botaoAjustes = botao(janela, "Ajustes", 62, function() abrirOculta(abaAtual == "opcoes" and "opcoes" or "ajustes") end)
  janela.botaoAjustes:SetPoint("RIGHT", atualizar, "LEFT", -4, 0)
  janela.botaoAjuda = botao(janela, "Ajuda", 54, function() abrirOculta("ajuda") end)
  janela.botaoAjuda:SetPoint("RIGHT", janela.botaoAjustes, "LEFT", -4, 0)
  janela.estado:SetWidth(392)
  if janela.estado.SetWordWrap then janela.estado:SetWordWrap(false) end
  janela.estado:SetJustifyH("LEFT")

  -- Abas penduradas embaixo da janela, como nas janelas do próprio jogo.
  local abas, anterior = {}, nil
  for k, aba in ipairs(ABAS_VISIVEIS) do
    local b
    for _, tentativa in ipairs({"PanelTabButtonTemplate", "CharacterFrameTabButtonTemplate"}) do
      local ok, feito = pcall(CreateFrame, "Button", "GoblinomicsJanelaTab" .. k, janela, tentativa)
      if ok and feito then b = feito; break end
    end
    if not b then error("nenhum modelo de aba do jogo existe neste cliente") end
    b:SetID(k)
    b:SetText(aba.rotulo)
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, b, 0) end
    if anterior then
      -- As abas novas encostam uma na outra; as antigas se sobrepõem um pouco.
      b:SetPoint("LEFT", anterior, "RIGHT", b.LeftActive and 1 or -15, 0)
    else
      b:SetPoint("TOPLEFT", janela, "BOTTOMLEFT", 11, 2)
    end
    b:SetScript("OnClick", function() trocarAba(aba.chave) end)
    b.chave = aba.chave
    abas[k], anterior = b, b
  end
  janela.Tabs, janela.numTabs = abas, #abas
  if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, janela, #abas) end
  janela.marcarAbas = function()
    local marcada = false
    for k, b in ipairs(abas) do
      if b.chave == abaAtual and PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, janela, k); marcada = true end
    end
    -- No Guia e nas Opções nenhuma aba da fileira fica marcada.
    if not marcada and PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, janela, 0) end
  end
  criarConteudo()
end

-- ---- Aparência "lisa": escura e dourada, como o site ----

local function criarLisa()
  pele = "lisa"
  P = {margem = 14, topo = -156, rodape = 11}
  janela = CreateFrame("Frame", nil, UIParent)
  janela:SetSize(LARGURA, -P.topo + LINHAS * ALTURA + 60)
  janela:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
  retangulo(janela, "BACKGROUND", COR.fundo):SetAllPoints(janela)
  contornar(janela, COR.borda)

  -- Faixa do título: ícone, nome, estado dos dados, atualizar e fechar.
  local faixa = retangulo(janela, "BORDER", COR.faixa)
  faixa:SetPoint("TOPLEFT", 1, -1)
  faixa:SetPoint("TOPRIGHT", -1, -1)
  faixa:SetHeight(42)
  local icone = janela:CreateTexture(nil, "ARTWORK")
  icone:SetSize(28, 28)
  icone:SetPoint("TOPLEFT", P.margem, -8)
  icone:SetTexture(G.ICONE)
  local titulo = texto(janela, "GameFontNormalLarge", COR.ouro)
  titulo:SetPoint("LEFT", icone, "RIGHT", 8, 0)
  titulo:SetText("Goblinomics")
  janela.estado = texto(janela, "GameFontHighlightSmall", COR.apagado)
  janela.estado:SetPoint("LEFT", titulo, "RIGHT", 14, -1)
  local fechar = botao(janela, "X", 24, function() janela:Hide() end)
  fechar:SetPoint("TOPRIGHT", -P.margem, -10)
  local atualizar = botao(janela, "Atualizar", 76, function() G.recarregar() end)
  atualizar:SetPoint("RIGHT", fechar, "LEFT", -8, 0)
  janela.botaoAjustes = botao(janela, "Ajustes", 58, function() abrirOculta(abaAtual == "opcoes" and "opcoes" or "ajustes") end)
  janela.botaoAjustes:SetPoint("RIGHT", atualizar, "LEFT", -6, 0)
  janela.botaoAjuda = botao(janela, "Ajuda", 50, function() abrirOculta("ajuda") end)
  janela.botaoAjuda:SetPoint("RIGHT", janela.botaoAjustes, "LEFT", -6, 0)
  janela.estado:SetWidth(326)
  if janela.estado.SetWordWrap then janela.estado:SetWordWrap(false) end
  janela.estado:SetJustifyH("LEFT")

  -- Abas: texto, com um traço dourado sob a que está aberta.
  local sobAbas = retangulo(janela, "BORDER", {COR.borda[1], COR.borda[2], COR.borda[3], 0.45})
  sobAbas:SetPoint("TOPLEFT", 1, -72)
  sobAbas:SetPoint("TOPRIGHT", -1, -72)
  sobAbas:SetHeight(1)
  local abas = {}
  for k, aba in ipairs(ABAS_VISIVEIS) do
    local b = CreateFrame("Button", nil, janela)
    local passoDaAba = math.floor((LARGURA - 2 * P.margem) / #ABAS_VISIVEIS)
    b:SetSize(passoDaAba - 2, 28)
    b:SetPoint("TOPLEFT", P.margem + (k - 1) * passoDaAba, -44)
    b.fundo = retangulo(b, "BACKGROUND", {1, 0.82, 0, 0.07})
    b.fundo:SetAllPoints(b)
    b.sublinhado = retangulo(b, "ARTWORK", COR.ouro)
    b.sublinhado:SetPoint("BOTTOMLEFT")
    b.sublinhado:SetPoint("BOTTOMRIGHT")
    b.sublinhado:SetHeight(2)
    local realce = retangulo(b, "HIGHLIGHT", COR.realce)
    realce:SetAllPoints(b)
    b.rotulo = texto(b, "GameFontNormal")
    b.rotulo:SetPoint("CENTER")
    b.rotulo:SetText(aba.rotulo)
    b.chave = aba.chave
    b:SetScript("OnClick", function() trocarAba(aba.chave) end)
    abas[k] = b
  end
  janela.marcarAbas = function()
    for _, b in ipairs(abas) do
      local ativa = b.chave == abaAtual
      b.rotulo:SetTextColor(unpack(ativa and COR.ouro or COR.apagado))
      if ativa then b.sublinhado:Show(); b.fundo:Show() else b.sublinhado:Hide(); b.fundo:Hide() end
    end
  end
  local rodape = retangulo(janela, "BORDER", COR.faixa)
  rodape:SetPoint("BOTTOMLEFT", 1, 1)
  rodape:SetPoint("BOTTOMRIGHT", -1, 1)
  rodape:SetHeight(44)
  criarConteudo()
end

local function criar()
  if GoblinomicsOpcoes.pele ~= "lisa" then
    local ok, erro = pcall(criarNoEstiloDoJogo)
    if ok then return end
    -- Algum modelo do jogo faltou ou se comportou diferente: esconde o que ficou pela metade e usa a lisa.
    dizer("a aparência do jogo falhou (" .. tostring(erro) .. "); usando a lisa.")
    if janela then janela:Hide() end
    janela = nil
  end
  criarLisa()
end

-- Abre ou fecha a janela; com uma aba pedida, abre nela.
function G.alternarJanela(aba)
  if not janela then criar() end
  if janela:IsShown() and not aba then
    janela:Hide()
  else
    if aba then
      -- para o "Voltar" de uma tela oculta saber de onde se veio
      if abaDe(aba).oculta and not abaDe(abaAtual).oculta then abaAnterior = abaAtual end
      abaAtual, deslocamento = aba, 0
    end
    selecionada = nil      -- a lista pode ter mudado com a janela fechada: a linha escolhida antes já não vale
    montar()
    janela:Show()
  end
end

-- ---- No vendedor: o que ele vende que rende no leilão ----

local function precoNoVendedor(k)
  -- A interface nova devolve uma tabela; a antiga, vários valores.
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local info = C_MerchantFrame.GetItemInfo(k)
    if info then return info.price, info.stackCount or 1, info.numAvailable end
  end
  if GetMerchantItemInfo then
    local _, _, preco, lote, disponiveis = GetMerchantItemInfo(k)
    return preco, lote or 1, disponiveis
  end
  return nil
end

-- Para a leitura dos preços em Favor, que fica mais acima no arquivo.
G.precoEmCobreNoVendedor = function(k) return (precoNoVendedor(k)) end

local function olharVendedor()
  if not GetMerchantNumItems or not GetMerchantItemLink then return end
  local achados = {}
  for k = 1, GetMerchantNumItems() do
    local link = GetMerchantItemLink(k)
    local id = link and tonumber(string.match(link, "item:(%d+)"))
    local i = id and D.itens[id]
    local preco, lote, disponiveis = precoNoVendedor(k)
    if i and i.m and preco and preco > 0 then
      local custo = preco / (lote or 1)
      local lucro = i.m * (1 - TAXA) - custo
      -- Só o que tem saída e sobra de pelo menos 20% sobre o que se paga aqui.
      if i.d and i.d >= 1 and lucro > custo * 0.2 then
        achados[#achados + 1] = {link = link, custo = custo, venda = i.m, lucro = lucro, d = i.d, limitado = disponiveis and disponiveis > 0}
      end
    end
  end
  if #achados == 0 then return end
  table.sort(achados, function(a, b) return a.lucro > b.lucro end)
  dizer("este vendedor tem " .. #achados .. (#achados == 1 and " item que rende" or " itens que rendem") .. " no leilão:")
  for k = 1, math.min(5, #achados) do
    local a = achados[k]
    dizer("  " .. a.link .. " custa " .. moeda(a.custo) .. ", vende a " .. moeda(a.venda) .. " (~" .. numero(a.d, true) .. "/dia)"
      .. (a.limitado and (OURO .. " · estoque limitado|r") or ""))
  end
end

-- Lê os preços em Favor do vendedor aberto e avisa quando há novidade. Na abertura, parte dos itens pode ainda
-- não ter chegado do servidor (vêm sem link): por isso a leitura se repete quando o vendedor atualiza a lista
-- e, de novo, um e três segundos depois.
local function lerEAvisar()
  if MerchantFrame and MerchantFrame.IsShown and not MerchantFrame:IsShown() then return end
  local leu, novos = pcall(lerPrecosEmFavor)
  if leu and novos > 0 then
    dizer("li " .. novos .. (novos == 1 and " preço" or " preços") .. " em Merchant's Favor deste vendedor. A lista fica na aba Favor.")
  elseif not leu then
    dizer("a leitura dos preços em Favor falhou: " .. tostring(novos))
  end
end
G.lerEAvisar = lerEAvisar

local quadro = CreateFrame("Frame")
quadro:RegisterEvent("MERCHANT_SHOW")
pcall(quadro.RegisterEvent, quadro, "MERCHANT_UPDATE")
quadro:SetScript("OnEvent", function(_, evento)
  lerEAvisar()
  if evento == "MERCHANT_UPDATE" then return end
  if C_Timer and C_Timer.After then
    C_Timer.After(1, lerEAvisar)
    C_Timer.After(3, lerEAvisar)
  end
  if GoblinomicsOpcoes and GoblinomicsOpcoes.vendedor == false then return end
  local ok, erro = pcall(olharVendedor)
  if not ok then dizer("a leitura do vendedor falhou: " .. tostring(erro)) end
end)
