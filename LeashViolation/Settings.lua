local _, addon = ...
local UI = SwicUI
local db

-- The English key is the fallback. Keep saved history and search IDs language-neutral.
local languages = {
    {"enUS", "English"}, {"deDE", "Deutsch"}, {"esES", "Español"},
    {"frFR", "Français"}, {"plPL", "Polski"}, {"ptBR", "Português (BR)"}, {"ruRU", "Русский"},
}
local columns = {deDE=1, esES=2, frFR=3, plPL=4, ptBR=5, ruRU=6}
local aliases = {enGB="enUS", esMX="esES", ptPT="ptBR"}
local column
local phrases = {
    ["General"] = {"Allgemein", "General", "Général", "Ogólne", "Geral", "Общие"},
    ["Settings"] = {"Einstellungen", "Ajustes", "Réglages", "Ustawienia", "Ajustes", "Настройки"},
    ["Theme"] = {"Design", "Tema", "Thème", "Motyw", "Tema", "Тема"},
    ["Language"] = {"Sprache", "Idioma", "Langue", "Język", "Idioma", "Язык"},
    ["Automatic"] = {"Automatisch", "Automático", "Automatique", "Automatycznie", "Automático", "Автоматически"},
    ["Scale"] = {"Größe", "Escala", "Échelle", "Skala", "Escala", "Масштаб"},
    ["Search settings…"] = {"Einstellungen durchsuchen …", "Buscar ajustes…", "Rechercher un réglage…", "Szukaj w ustawieniach…", "Pesquisar ajustes…", "Поиск по настройкам…"},
    ["No matching settings"] = {"Keine passenden Einstellungen", "No se encontraron ajustes", "Aucun réglage trouvé", "Brak pasujących ustawień", "Nenhum ajuste encontrado", "Настройки не найдены"},
    ["Minimap button"] = {"Minikarten-Button", "Botón del minimapa", "Bouton de la minicarte", "Przycisk na minimapie", "Botão do minimapa", "Кнопка на миникарте"},
    ["Expand on hover"] = {"Bei Mauszeiger öffnen", "Abrir al pasar el cursor", "Ouvrir au survol", "Rozwiń po najechaniu", "Abrir ao passar o mouse", "Раскрывать при наведении"},
    ["Use global theme"] = {"Globales Design nutzen", "Usar el tema global", "Utiliser le thème global", "Używaj wspólnego motywu", "Usar tema global", "Использовать общую тему"},
    ["Follow the last theme picked in any SwicUI add-on. Turn off to restore this add-on's own theme."] = {
        "Verwendet das zuletzt in einem SwicUI-Addon gewählte Design. Ausschalten, um das eigene Design dieses Addons wiederherzustellen.",
        "Usa el último tema elegido en cualquier complemento de SwicUI. Desactiva esta opción para restaurar el tema propio de este complemento.",
        "Utilise le dernier thème choisi dans un addon SwicUI. Désactivez cette option pour rétablir le thème propre à cet addon.",
        "Używaj ostatniego motywu wybranego w dowolnym dodatku SwicUI. Wyłącz, aby przywrócić własny motyw tego dodatku.",
        "Usa o último tema escolhido em qualquer addon do SwicUI. Desative para restaurar o tema próprio deste addon.",
        "Использовать последнюю тему, выбранную в любом аддоне SwicUI. Отключите, чтобы вернуть собственную тему этого аддона."
    },
    ["Match my class"] = {"Passend zur Klasse", "Según mi clase", "Selon ma classe", "Dopasuj do klasy", "Usar minha classe", "По моему классу"},
    ["Class"] = {"Klasse", "Clase", "Classe", "Klasa", "Classe", "Класс"},
    ["Faction"] = {"Fraktion", "Facción", "Faction", "Frakcja", "Facção", "Фракция"},
    ["Festive"] = {"Feiertage", "Festivo", "Fêtes", "Świąteczne", "Festivo", "Праздники"},
    ["On"] = {"An", "Activado", "Oui", "Wł.", "Ativado", "Вкл."},
    ["Off"] = {"Aus", "Desactivado", "Non", "Wył.", "Desativado", "Выкл."},
    ["Alliance"] = {"Allianz", "Alianza", "Alliance", "Przymierze", "Aliança", "Альянс"},
    ["Horde"] = {"Horde", "Horda", "Horde", "Horda", "Horda", "Орда"},
    ["Winter Veil"] = {"Winterhauchfest", "Festival de Invierno", "Voile d’hiver", "Zimowa Uczta", "Véu de Inverno", "Зимний Покров"},
    ["Default"] = {"Standard", "Predeterminado", "Par défaut", "Domyślny", "Padrão", "По умолчанию"},
    ["Citadel"] = {"Zitadelle", "Ciudadela", "Citadelle", "Cytadela", "Cidadela", "Цитадель"},
    ["Emberforge"] = {"Glutschmiede", "Forja de ascuas", "Forge des braises", "Kuźnia Żaru", "Forja de Brasas", "Кузня углей"},
    ["Parchment"] = {"Pergament", "Pergamino", "Parchemin", "Pergamin", "Pergaminho", "Пергамент"},
    ["Warrior"] = {"Krieger", "Guerrero", "Guerrier", "Wojownik", "Guerreiro", "Воин"},
    ["Paladin"] = {"Paladin", "Paladín", "Paladin", "Paladyn", "Paladino", "Паладин"},
    ["Hunter"] = {"Jäger", "Cazador", "Chasseur", "Łowca", "Caçador", "Охотник"},
    ["Rogue"] = {"Schurke", "Pícaro", "Voleur", "Łotrzyk", "Ladino", "Разбойник"},
    ["Priest"] = {"Priester", "Sacerdote", "Prêtre", "Kapłan", "Sacerdote", "Жрец"},
    ["Shaman"] = {"Schamane", "Chamán", "Chaman", "Szaman", "Xamã", "Шаман"},
    ["Mage"] = {"Magier", "Mago", "Mage", "Mag", "Mago", "Маг"},
    ["Warlock"] = {"Hexenmeister", "Brujo", "Démoniste", "Czarnoksiężnik", "Bruxo", "Чернокнижник"},
    ["Druid"] = {"Druide", "Druida", "Druide", "Druid", "Druida", "Друид"},
    ["Warning sound"] = {"Warnton", "Sonido de alerta", "Son d’alerte", "Dźwięk alertu", "Som de alerta", "Звук оповещения"},
    ["Alarm clock"] = {"Wecker", "Despertador", "Réveil", "Budzik", "Despertador", "Будильник"},
    ["Sound"] = {"Ton", "Sonido", "Son", "Dźwięk", "Som", "Звук"},
    ["Raid warning"] = {"Raidwarnung", "Aviso de banda", "Alerte de raid", "Alarm rajdowy", "Alerta de raide", "Рейд"},
    ["Boss warning"] = {"Bosswarnung", "Aviso de jefe", "Alerte de boss", "Alarm bossa", "Alerta de chefe", "Босс"},
    ["Ready check"] = {"Bereitschaft", "Listos", "Appel", "Gotowość", "Prontidão", "Готовность"},
    ["Map ping"] = {"Kartensignal", "Señal del mapa", "Ping de carte", "Sygnał mapy", "Sinal do mapa", "Метка карты"},
    ["PvP queue"] = {"PvP-Warteliste", "Cola JcJ", "File JcJ", "Kolejka PvP", "Fila JxJ", "Очередь PvP"},
    ["Selected"] = {"Ausgewählt", "Elegido", "Sélectionné", "Wybrano", "Selecionado", "Выбрано"},
    ["Click to select and preview."] = {
        "Klicken zum Auswählen und Anhören.",
        "Haz clic para elegir y escuchar.",
        "Cliquer pour choisir et écouter.",
        "Kliknij, aby wybrać i odsłuchać.",
        "Clique para selecionar e ouvir.",
        "Нажмите, чтобы выбрать и прослушать."
    },
    ["Keep logging without sound."] = {
        "Ohne Ton weiter aufzeichnen.",
        "Seguir registrando sin sonido.",
        "Continuer à enregistrer sans son.",
        "Zapisuj historię bez dźwięku.",
        "Continuar registrando sem som.",
        "Записывать события без звука."
    },
    ["On-screen warning"] = {"Bildschirmwarnung", "Alerta en pantalla", "Alerte à l’écran", "Alert na ekranie", "Alerta na tela", "Оповещение на экране"},
    ["Outdoors and in dungeons"] = {
        "Im Freien und in Dungeons",
        "En exteriores y mazmorras",
        "En extérieur et en donjon",
        "W otwartym świecie i lochach",
        "Ao ar livre e em masmorras",
        "В открытом мире и подземельях"
    },
    ["Choose and preview"] = {"Auswählen und anhören", "Elige y escucha", "Choisir et écouter", "Wybierz i odsłuchaj", "Selecione e ouça", "Выберите и прослушайте"},
    ["Test alert"] = {"Testwarnung", "Probar alerta", "Tester l’alerte", "Test alertu", "Testar alerta", "Проверка оповещения"},
    ["Does not change history"] = {"Ändert den Verlauf nicht", "No modifica el historial", "Ne modifie pas l’historique", "Nie zmienia historii", "Não altera o histórico", "Не меняет историю"},
    ["Preview"] = {"Test", "Probar", "Aperçu", "Sprawdź", "Testar", "Проверить"},
    ["Muted"] = {"Stumm", "Silenciado", "Désactivé", "Wyciszono", "Sem som", "Без звука"},
    ["Drawer mode"] = {"Schubladenmodus", "Modo cajón", "Mode tiroir", "Tryb szuflady", "Modo gaveta", "Выдвижная панель"},
    ["Off: open history in a window"] = {
        "Aus: Verlauf im Fenster öffnen",
        "Sin activar: historial en ventana",
        "Désactivé : historique dans une fenêtre",
        "Wył.: otwórz historię w oknie",
        "Desativado: abrir histórico em janela",
        "Выкл.: история в отдельном окне"
    },
    ["Right-click for settings"] = {"Rechtsklick: Einstellungen", "Clic derecho para ajustes", "Clic droit : réglages", "Prawy przycisk: ustawienia", "Botão direito: configurações", "ПКМ: настройки"},
    ["Click the chevron to keep history open"] = {
        "Pfeil anklicken, um den Verlauf anzuheften",
        "Haz clic en la flecha para fijar el historial",
        "Cliquer sur la flèche pour garder l’historique",
        "Kliknij strzałkę, aby przypiąć historię",
        "Clique na seta para fixar o histórico",
        "Нажмите стрелку, чтобы закрепить историю"
    },
    ["Left-click: history. Right-click: settings."] = {
        "Linksklick: Verlauf. Rechtsklick: Einstellungen.",
        "Clic izquierdo: historial. Clic derecho: ajustes.",
        "Clic gauche : historique. Clic droit : réglages.",
        "Lewy przycisk: historia. Prawy: ustawienia.",
        "Botão esquerdo: histórico. Direito: configurações.",
        "ЛКМ: история. ПКМ: настройки."
    },
    ["No side pulls recorded."] = {
        "Keine zusätzlichen Pulls.",
        "No hay enemigos adicionales registrados.",
        "Aucun groupe attiré par erreur.",
        "Brak dodatkowych pulli.",
        "Nenhum inimigo extra registrado.",
        "Лишних пулов не было."
    },
    ["%d second ago"] = {"vor %d Sek.", "hace %d s", "il y a %d s", "%d s temu", "há %d s", "%d с назад"},
    ["%d minute ago"] = {"vor %d Min.", "hace %d min", "il y a %d min", "%d min temu", "há %d min", "%d мин назад"},
    ["Butt pulled"] = {"Körperpull", "Por proximidad", "Par proximité", "Ciałem", "Por proximidade", "Телом"},
    ["Pet pull"] = {"Pet-Pull", "Por mascota", "Familier", "Przez peta", "Ajudante", "Питомец"},
    ["your pet"] = {"dein Begleiter", "tu mascota", "votre familier", "twój pet", "seu ajudante", "ваш питомец"},
    ["Party pet"] = {"Gruppenbegleiter", "Mascota del grupo", "Familier du groupe", "Pet z grupy", "Ajudante do grupo", "Питомец группы"},
    ["Party %s"] = {"Gruppe %s", "Grupo %s", "Groupe %s", "Grupa %s", "Grupo %s", "Группа %s"},
    ["Unknown mob"] = {"Unbekannter Gegner", "Enemigo desconocido", "Ennemi inconnu", "Nieznany przeciwnik", "Inimigo desconhecido", "Неизвестный противник"},
    ["Possible pet pull: %s on %s"] = {
        "Möglicher Pet-Pull: %s greift %s an",
        "Posible atracción por mascota: %s ataca a %s",
        "Attaque possible du familier : %s cible %s",
        "Możliwy pull peta: %s atakuje %s",
        "Possível puxada do ajudante: %s ataca %s",
        "Возможный пул питомцем: %s атакует %s"
    },
    ["Butt pulled: %s"] = {"Körperpull: %s", "Por proximidad: %s", "Attiré par proximité : %s", "Pull ciałem: %s", "Por proximidade: %s", "Пул телом: %s"},
    ["Test: Possible pet pull on %s"] = {
        "Test: Möglicher Pet-Pull (%s)",
        "Prueba: posible atracción por mascota (%s)",
        "Test : aggro possible du familier (%s)",
        "Test: możliwy pull peta (%s)",
        "Teste: possível puxada do ajudante (%s)",
        "Тест: возможный пул питомцем (%s)"
    },
    ["Unseen mob on your pet"] = {
        "Ein unsichtbarer Gegner greift deinen Begleiter an",
        "Un enemigo no visible ataca a tu mascota",
        "Un ennemi hors de vue attaque votre familier",
        "Niewidoczny przeciwnik atakuje twojego peta",
        "Inimigo fora de vista atacando seu ajudante",
        "Вашего питомца атакует противник вне поля зрения"
    },
    ["recording"] = {"Aufnahme läuft", "grabando", "enregistrement en cours", "nagrywanie", "gravando", "идёт запись"},
    ["frozen"] = {"angehalten", "en pausa", "en pause", "wstrzymano", "em pausa", "запись остановлена"},
    ["trace frozen. /reload after combat to save it. /leash debug on resumes."] = {
        "Aufnahme angehalten. Nach dem Kampf mit /reload speichern. Fortsetzen: /leash debug on.",
        "registro en pausa. Usa /reload tras el combate para guardarlo. Reanuda con /leash debug on.",
        "enregistrement en pause. Après le combat, tapez /reload pour sauvegarder. Reprise : /leash debug on.",
        "zapis wstrzymany. Po walce wpisz /reload, aby go zapisać. Wznów: /leash debug on.",
        "registro pausado. Use /reload após o combate para salvar e /leash debug on para retomar.",
        "запись остановлена. Сохраните после боя: /reload. Продолжить: /leash debug on."
    },
    ["recording. /leash mark freezes the trace."] = {
        "Aufnahme läuft. Mit /leash mark anhalten.",
        "grabando. Pausa con /leash mark.",
        "enregistrement en cours. Pause : /leash mark.",
        "nagrywanie. Wstrzymaj: /leash mark.",
        "gravando. Use /leash mark para pausar.",
        "идёт запись. Остановить: /leash mark."
    },
    ["%s (%d/1024). /leash mark to freeze, /leash debug on to resume."] = {
        "%s (%d/1024). Anhalten: /leash mark, fortsetzen: /leash debug on.",
        "%s (%d/1024). Pausa con /leash mark y reanuda con /leash debug on.",
        "%s (%d/1024). Pause : /leash mark, reprise : /leash debug on.",
        "%s (%d/1024). Wstrzymaj: /leash mark, wznów: /leash debug on.",
        "%s (%d/1024). Pausar: /leash mark, retomar: /leash debug on.",
        "%s (%d/1024). Остановить: /leash mark, продолжить: /leash debug on."
    },
}
phrases["%d seconds ago"] = phrases["%d second ago"]
phrases["%d minutes ago"] = phrases["%d minute ago"]

local function L(key, ...)
    local text = column and phrases[key] and phrases[key][column] or key
    if select("#", ...) > 0 then return text:format(...) end
    return text
end
addon.L = L

local sounds = {
    {"raid", "Raid warning", SOUNDKIT.RAID_WARNING},
    {"boss", "Boss warning", SOUNDKIT.RAID_BOSS_EMOTE_WARNING},
    {"ready", "Ready check", SOUNDKIT.READY_CHECK},
    {"ping", "Map ping", SOUNDKIT.MAP_PING},
    {"alarm", "Alarm clock", SOUNDKIT.ALARM_CLOCK_WARNING_1},
    {"queue", "PvP queue", SOUNDKIT.PVP_THROUGH_QUEUE},
    {"off", "Off"},
}

local function selectedSound()
    for _, sound in ipairs(sounds) do
        if sound[1] == db.sound then return sound end
    end
    return sounds[1]
end

local previewHandle
local function play(preview)
    if previewHandle then StopSound(previewHandle); previewHandle = nil end
    local kit = selectedSound()[3]
    if not kit then return end
    local played, handle = PlaySound(kit)
    if preview and played then previewHandle = handle end
end

function addon.alert(message, preview)
    if db.enabled.message ~= false then
        RaidWarningFrame:AddMessage(message, {r=1, g=.55, b=.16}, 5)
    end
    play(preview)
end

local pages = {
    {key="General", name="General"},
    {key="Theme", name="Theme"},
    {key="Sound", name="Sound"},
    {key="Language", name="Language"},
}

local function themeGroups(follow, active, class)
    local byID, groups = {}, {}
    for _, theme in ipairs(UI.themes) do byID[theme.id] = theme end
    local function section(name, ids)
        local rows = {}
        for _, key in ipairs(ids) do
            local auto = key == "auto"
            local theme = byID[auto and class or key]
            if theme then
                local variant = UI.variants[theme.id]
                local match = auto == (follow == true and byID[class] ~= nil)
                local art = match and active == variant.id
                rows[#rows+1] = {
                    key=key, label=L(auto and "Match my class" or theme.name), search=theme.name,
                    preview=theme, variant=variant, variantOn=art, value="",
                    on=art or (match and active == theme.id),
                }
            end
        end
        groups[#groups+1] = {key="Theme:"..name, name=name, rows=rows}
    end
    section("General", {"default","citadel","ember","parchment"})
    section("Faction", {"alliance","horde"})
    section("Class", {"auto","DRUID","HUNTER","MAGE","PALADIN","PRIEST","ROGUE","SHAMAN","WARLOCK","WARRIOR"})
    section("Festive", {"winter"})
    return groups
end

function addon.settings(saved, host, opts, class)
    db = saved
    local showMinimap = host.ui.minimap(db, opts.open)
    local f, selected, sync, pickLanguage
    local pos = db.settingsPosition or {anchor="CENTER", x=0, y=0}
    db.settingsPosition = pos
    pos.enabled, pos.scalePercent, pos.theme = {drawer=false}, db.scalePercent, host.theme.id

    local function draw()
        local sound = selectedSound()
        local choices = {}
        for i, option in ipairs(sounds) do
            local on = option == sound
            choices[i] = {key=option[1], label=L(option[2]), sound=true, on=on,
                value=on and L("Selected") or "", icon=on and "C" or "0", muted=not on,
                tip=L(option[3] and "Click to select and preview." or "Keep logging without sound.")}
        end
        local test = db.enabled.message ~= false or sound[3] ~= nil
        local general = {key="General", name="General", rows={
            {key="message", label=L("On-screen warning"), detail=L("Outdoors and in dungeons"), on=db.enabled.message ~= false},
            {key="sound", label=L("Warning sound"), detail=L("Choose and preview"), icon="V", value=L(sound[2])},
            {key="test", label=L("Test alert"), detail=L("Does not change history"), icon="A",
                value=L(test and "Preview" or "Muted"), muted=not test},
            {key="drawer", label=L("Drawer mode"), detail=L("Off: open history in a window"), on=db.enabled.drawer},
            {key="minimap", label=L("Minimap button"), detail=L("Right-click for settings"), on=db.enabled.minimap},
        }}
        if host.ClaimDrawer then
            table.insert(general.rows, 5, {
                key="expandOnHover", label=L("Expand on hover"), detail=L("Click the chevron to keep history open"),
                on=db.enabled.expandOnHover ~= false,
            })
        end
        local follow = db.classTheme
        if sync then follow=sync.follow end
        local themes = {key="Theme", name="Theme", children=themeGroups(follow, host.theme.id, class)}
        if sync then table.insert(themes.children[1].rows,1,sync:Row()) end
        local audio = {key="Sound", name="Sound", rows=choices}
        local language = {key="Language", name="Language", rows={}}
        local function choice(code, name)
            local on = db.language == code
            table.insert(language.rows, {key=code or "autoLanguage", language=true, code=code,
                label=name, value="", on=on, icon=on and "C" or "0"})
        end
        choice(nil, L("Automatic"))
        for _, lang in ipairs(languages) do choice(lang[1], lang[2]) end
        local first = f:Layout(2, false, L("Settings"))
        local start, query = f:LayoutSearch(first, true)
        local search = query ~= ""
        f:Navigation(pages, not search and selected or nil)
        local groups = search and {general, themes, audio, language} or selected == "Theme" and themes.children
            or {selected == "Sound" and audio or selected == "Language" and language or general}
        f:Render(groups, {start=start, flat=not search and selected ~= "Theme", empty=L("No matching settings")})
    end

    local function applyLanguage(code, initial)
        db.language = code
        local locale = code or GetLocale()
        column = columns[aliases[locale] or locale]
        if initial then return end
        if host:IsShown() and not host:IsClosing() then opts.redraw() end
        if f:IsShown() then draw() end
    end
    if UI.bindLanguage then
        pickLanguage = UI.bindLanguage(opts.id, db.language, applyLanguage)
    else
        pickLanguage = applyLanguage
        applyLanguage(db.language, true)
    end

    local function selectPage(page)
        f:ResetSearch()
        f:ResetScroll()
        selected = page
        f:Show()
        draw()
    end
    local function click(row, _, artistic)
        if row.language then
            f:ResetSearch()
            f:ResetScroll()
            pickLanguage(row.code)
        elseif row.key=="themeSync" then
            sync:Toggle()
        elseif row.preview then
            local id = (artistic and row.variant or row.preview).id
            if sync then return sync:Pick(id,row.key=="auto") end
            db.classTheme = row.key == "auto"
            host:SetTheme(id)
            f:SetTheme(id)
        elseif row.key == "drawer" then
            addon.setDrawer(not row.on)
            draw()
        elseif row.key == "sound" then
            selectPage("Sound")
        elseif row.key == "test" then
            local pet = UnitName("pet")
            if (issecretvalue and issecretvalue(pet)) or not pet then pet = L("your pet") end
            addon.alert(L("Test: Possible pet pull on %s", pet), true)
        else
            if row.sound then
                db.sound = row.key
                play(true)
            else
                db.enabled[row.key] = not row.on
                if row.key == "minimap" then showMinimap(db.enabled.minimap) end
            end
            draw()
        end
    end
    local function open() selectPage("General") end
    f = UI.new({
        id="LeashViolationSettings", title=opts.title, translate=L, tabs=opts.tabs, logo=opts.logo,
        open=open, select=open, redraw=draw, sidebar=selectPage, click=click,
        scaleChanged=function(n) db.scalePercent=n; host:Resize() end,
    }, pos)
    if UI.bindThemes then sync=UI.bindThemes(host,f,db,class) end
    return open
end
