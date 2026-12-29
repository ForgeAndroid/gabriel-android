format binary as 'axml'
include 'dex/forgeaxml.inc'
include 'config.inc'

defattr "hasCode", $0101000C
defattr "glEsVersion", $01010281
defattr "extractNativeLibs", $010104EA

defattr "isGame", $010103F4
defattr "resizeableActivity", $010104F6
defattr "appCategory", $01010545

macro _manifest
    element "manifest"
        attr_plain "package", APP_PACKAGE
        attr_int "versionCode", 20101
        attr_str "versionName", "2.1.0"
        attr_int "installLocation", 0
        element "uses-sdk"
            attr_int "minSdkVersion", MIN_SDK
            attr_int "targetSdkVersion", 35
        end element
        element "uses-permission"
            attr_str "name", "android.permission.VIBRATE"
        end element
        element "uses-feature"
            attr_int "glEsVersion", $00020000
        end element
        element "uses-feature"
            attr_str "name", "android.hardware.touchscreen"
            attr_bool "required", 0
        end element
        element "uses-feature"
            attr_str "name", "android.hardware.sensor.accelerometer"
            attr_bool "required", 0
        end element
        element "uses-feature"
            attr_str "name", "android.hardware.gamepad"
            attr_bool "required", 0
        end element
        element "application"
            attr_ref "theme", 16974383 ; Theme.Material.NoActionBar.Fullscreen
            attr_str "label", "GABRIEL"
            attr_ref "icon", $7f010000
            attr_bool "hasCode", 0
            attr_bool "allowBackup", 1
            attr_bool "isGame", 1
            attr_bool "extractNativeLibs", 1
            attr_bool "resizeableActivity", 1
            attr_int "appCategory", 0 ; game
            element "activity"
                attr_str "name", "android.app.NativeActivity"
                attr_bool "exported", 1
                attr_int "launchMode", 2 ; singleTask
                attr_int "screenOrientation", 6 ; sensorLandscape
                attr_int "configChanges", $40007FFF ; handle configuration changes in NativeActivity
                element "meta-data"
                    attr_str "name", "android.app.lib_name"
                    attr_str "value", LIBRARY
                end element
                element "intent-filter"
                    element "action"
                        attr_str "name", "android.intent.action.MAIN"
                    end element
                    element "category"
                        attr_str "name", "android.intent.category.LAUNCHER"
                    end element
                end element
            end element
        end element
    end element
end macro
axml_file _manifest
