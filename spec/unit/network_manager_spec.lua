describe("network_manager module", function()
    local Device
    local turn_on_wifi_called
    local turn_off_wifi_called
    local obtain_ip_called
    local release_ip_called

    local function clearState()
        G_reader_settings:saveSetting("auto_restore_wifi", true)
        turn_on_wifi_called = 0
        turn_off_wifi_called = 0
        obtain_ip_called = 0
        release_ip_called = 0
    end

    setup(function()
        require("commonrequire")
        Device = require("device")
        function Device:initNetworkManager(NetworkMgr)
            function NetworkMgr:turnOnWifi(callback)
                turn_on_wifi_called = turn_on_wifi_called + 1
                if callback then
                    callback()
                end
            end
            function NetworkMgr:turnOffWifi(callback)
                turn_off_wifi_called = turn_off_wifi_called + 1
                if callback then
                    callback()
                end
            end
            function NetworkMgr:obtainIP(callback)
                obtain_ip_called = obtain_ip_called + 1
                if callback then
                    callback()
                end
            end
            function NetworkMgr:releaseIP(callback)
                release_ip_called = release_ip_called + 1
                if callback then
                    callback()
                end
            end
            function NetworkMgr:restoreWifiAsync()
                self:turnOnWifi()
                self:obtainIP()
            end
        end
        function Device:hasWifiRestore()
            return true
        end
    end)

    it("should restore wifi in init if wifi was on", function()
        package.loaded["ui/network/manager"] = nil
        clearState()
        G_reader_settings:saveSetting("wifi_was_on", true)
        local network_manager = require("ui/network/manager") --luacheck: ignore
        assert.is.same(turn_on_wifi_called, 1)
        assert.is.same(turn_off_wifi_called, 0)
        assert.is.same(obtain_ip_called, 1)
        assert.is.same(release_ip_called, 0)
    end)

    it("should not restore wifi in init if wifi was off", function()
        package.loaded["ui/network/manager"] = nil
        clearState()
        G_reader_settings:saveSetting("wifi_was_on", false)
        local network_manager = require("ui/network/manager") --luacheck: ignore
        assert.is.same(turn_on_wifi_called, 0)
        assert.is.same(turn_off_wifi_called, 0)
        assert.is.same(obtain_ip_called, 0)
        assert.is.same(release_ip_called, 0)
    end)

    teardown(function()
        function Device:initNetworkManager() end
        function Device:hasWifiRestore() return false end
        package.loaded["ui/network/manager"] = nil
    end)
end)

describe("NetworkMgr's borrowed Wi-Fi", function()
    local Device, NetworkMgr, UIManager
    local radio, turned_off, hasSeamlessWifiToggle

    setup(function()
        require("commonrequire")
        Device = require("device")
        UIManager = require("ui/uimanager")
        function Device:initNetworkManager(mgr)
            function mgr:turnOnWifi(callback)
                radio = true
                if callback then callback() end
            end
            function mgr:turnOffWifi(callback)
                radio = false
                turned_off = turned_off + 1
                if callback then callback() end
            end
            function mgr:isWifiOn() return radio end
            function mgr:isConnected() return radio end
        end
        function Device:hasWifiRestore() return false end
        hasSeamlessWifiToggle = Device.hasSeamlessWifiToggle
        function Device:hasSeamlessWifiToggle() return true end
    end)

    before_each(function()
        radio, turned_off = false, 0
        package.loaded["ui/network/manager"] = nil
        G_reader_settings:saveSetting("wifi_was_on", false)
        G_reader_settings:saveSetting("wifi_enable_action", "turn_on")
        NetworkMgr = require("ui/network/manager")
        stub(NetworkMgr, "sentPackets")
    end)

    after_each(function()
        NetworkMgr:forgetBorrowedWifi()
        NetworkMgr:unscheduleConnectivityCheck()
    end)

    -- The checks that would run every two seconds.
    local function wait(checks)
        local quiet = 0
        for _i = 1, checks do
            if not NetworkMgr.borrowed then return end
            local schedule = stub(UIManager, "scheduleIn")
            NetworkMgr:checkBorrowedWifi(quiet)
            quiet = schedule.calls[1] and schedule.calls[1].vals[5] or 0
            schedule:revert()
        end
    end

    local function connect()
        local ran = false
        NetworkMgr:runWhenConnected(function() ran = true end)
        NetworkMgr:unscheduleConnectivityCheck()
        NetworkMgr:connectivityCheck(1, function() ran = true end)
        assert.is_true(ran)
    end

    it("goes off after a job that turned it on", function()
        connect()
        assert.is_true(radio)
        assert.is_false(G_reader_settings:isTrue("wifi_was_on"))
        wait(2)
        assert.is_false(radio)
    end)

    it("stays on when it was on before the job", function()
        radio = true
        NetworkMgr:runWhenConnected(function() end)
        assert.is_false(NetworkMgr.borrowed)
        wait(5)
        assert.is_true(radio)
    end)

    it("stays on while something holds it", function()
        local open = true
        connect()
        NetworkMgr:holdWifi(function() return open end)
        wait(5)
        assert.is_true(radio)
        open = false
        wait(2)
        assert.is_false(radio)
    end)

    it("stays on while much is being sent", function()
        local sent = 0
        connect()
        NetworkMgr.sentPackets:revert()
        function NetworkMgr:sentPackets()
            sent = sent + 100
            return sent
        end
        wait(1) -- the first check has nothing to compare with
        wait(5)
        assert.is_true(radio)
    end)

    it("waits for the connection", function()
        NetworkMgr:runWhenConnected(function() end)
        assert.is_true(NetworkMgr.pending_connection)
        wait(5)
        assert.is_true(radio)
    end)

    it("goes off when connecting fails, and leaves the switch as it was", function()
        NetworkMgr.wifi_was_on = true
        NetworkMgr:runWhenConnected(function() end)
        NetworkMgr:connectivityCheck(180)
        assert.is_false(radio)
        assert.is_false(NetworkMgr.borrowed)
        assert.is_true(NetworkMgr.wifi_was_on)
    end)

    it("stays on when someone turns it on during the job", function()
        connect()
        NetworkMgr:enableWifi(nil, true)
        assert.is_false(NetworkMgr.borrowed)
        assert.is_true(radio)
    end)

    it("goes off after a second job right after the first, while the radio still looks on", function()
        connect()
        wait(2)
        assert.are.equal(1, turned_off)
        radio = true
        function NetworkMgr:isConnected() return false end
        NetworkMgr:runWhenConnected(function() end)
        assert.is_true(NetworkMgr.borrowed)
    end)

    teardown(function()
        function Device:initNetworkManager() end
        Device.hasSeamlessWifiToggle = hasSeamlessWifiToggle
        G_reader_settings:delSetting("wifi_enable_action")
        package.loaded["ui/network/manager"] = nil
    end)
end)

describe("NetworkMgr:hasLeaseForCurrentNetwork", function()
    local NetworkMgr

    setup(function()
        require("commonrequire")
        local Device = require("device")
        function Device:initNetworkManager(mgr)
            -- Minimal stubs so manager.lua initialises without errors.
            function mgr:turnOnWifi() end
            function mgr:turnOffWifi() end
            function mgr:obtainIP() end
            function mgr:releaseIP() end
            function mgr:restoreWifiAsync() end
        end
        function Device:hasWifiRestore() return false end
    end)

    before_each(function()
        package.loaded["ui/network/manager"] = nil
        G_reader_settings:saveSetting("wifi_was_on", false)
        NetworkMgr = require("ui/network/manager")
    end)

    after_each(function()
        package.loaded["ui/network/manager"] = nil
    end)

    it("returns false when not connected", function()
        -- Override isConnected so we don't need a real interface.
        function NetworkMgr:isConnected() return false end
        assert.is_false(NetworkMgr:hasLeaseForCurrentNetwork())
    end)

    it("returns true when backend cannot report an SSID (non-wpa_supplicant platforms)", function()
        function NetworkMgr:isConnected() return true end
        -- getCurrentNetwork() is a no-op stub that returns nil on non-Kobo builds.
        function NetworkMgr:getCurrentNetwork() return nil end
        assert.is_true(NetworkMgr:hasLeaseForCurrentNetwork())
    end)

    it("returns true when connected and lease matches the current SSID (no churn)", function()
        function NetworkMgr:isConnected() return true end
        function NetworkMgr:getCurrentNetwork() return {ssid = "HomeNet"} end
        NetworkMgr.lease_ssid = "HomeNet"
        assert.is_true(NetworkMgr:hasLeaseForCurrentNetwork())
    end)

    it("returns false when lease_ssid differs from current SSID (stale lease)", function()
        function NetworkMgr:isConnected() return true end
        function NetworkMgr:getCurrentNetwork() return {ssid = "OfficeNet"} end
        NetworkMgr.lease_ssid = "HomeNet"   -- still holds the lease from the old network
        assert.is_false(NetworkMgr:hasLeaseForCurrentNetwork())
    end)

    it("returns false when lease_ssid is nil even though a SSID is reported", function()
        function NetworkMgr:isConnected() return true end
        function NetworkMgr:getCurrentNetwork() return {ssid = "SomeNet"} end
        NetworkMgr.lease_ssid = nil
        assert.is_false(NetworkMgr:hasLeaseForCurrentNetwork())
    end)

    teardown(function()
        local Device = require("device")
        function Device:initNetworkManager() end
        function Device:hasWifiRestore() return false end
        package.loaded["ui/network/manager"] = nil
    end)
end)
