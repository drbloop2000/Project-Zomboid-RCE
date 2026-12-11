# Project-Zomboid-RCE

In late September of 2026, I discovered a sandbox escape vulnerability in Project Zomboid that enables Remote Code Execution from a Lua mod.

<img width="302" height="200" alt="image" src="https://github.com/user-attachments/assets/600e9415-6a74-40cd-ad14-776f67e9d61a" />


## Project-Zomboid

Project Zomboid is an open-world zombie survival game written in Java, with probably 10 million or more copies sold world-wide.

As said, the game is programmed in Java, it also has a workshop for Lua mods and naturally, it supports a large modding community via the workshop.

I reported this RCE in September 2026 and it was patched in October. 

## Decompiling the game

It being written in Java is mostly a good thing and a bad thing for me.

Java is pretty easy to reverse when decompiled, but I also do not know much Java. 

When I found out it was made in Java I almost gave up, I do not like Java, and I have no interest or passion in learning more about it, but besides that I decided to solider on anyway.

I was able to successfully decompile the game with Vineflower.

Ironically, this was not my first time playing around with Project Zomboid's Lua sandbox, where I tried the basics and failed.

The game uses Kahlua to run Lua 5.1 which is an open-source Lua virtual machine written in pure Java *(go figure)*

Most of the sandbox is pretty sane, they do a good job at doing the obvious (ex. stripping os, package, all of that)..

It was no surprise to me that the game had custom globals pushed to the function environment.

## Finding the vulnerability

Now that I had a decompile I'm more interested in functions that is accessible to Lua that interacts with the OS (either by file operations, and OS) grepping for the word `save` gives us plenty of results.

Upon one of these results was a function called `saveSpawnPointsFile` which was exposed to Lua.

## saveSpawnPointsFile

This function caught my eye because it had two keyword(s) in it: "save" and "File"

So obviously this function interacts with the file-system.

<img width="452" height="442" alt="image" src="https://github.com/user-attachments/assets/6a8a8604-89e7-48ec-a485-31b1dc26fd0e" />


Looking at their API page (https://zomboid-javadoc.com/41.78/zombie/network/ServerSettings.html) gives us a few hints on what this function did besides decompilation.

```java
public boolean saveSpawnPointsFile(String string,
 KahluaTable kahluaTable)
```
 The function takes in a string and a table, I automatically asssumed the string was the path and the table was probably contents.

 <img width="826" height="74" alt="image" src="https://github.com/user-attachments/assets/7df66995-99d0-47fb-951e-c3fab96823f1" />


Interestingly, there was no path sanitization at first glance, let's dig deeper.

Savepointstable does the following here:

```java
public boolean savePointsTable(String fileName, KahluaTable professionsTable) {
   ArrayList<SpawnRegions.Profession> professions = this.parseProfessionsTable(professionsTable);
   return professions != null ? this.savePointsFile(fileName, professions) : false;
}
```

abstractions after abstractions... no sign of sanitization yet.. let's go one layer deeper!

```java
public boolean savePointsFile(String fileName, ArrayList<SpawnRegions.Profession> professions) {
   File file = new File(fileName);
   DebugLog.log("writing " + fileName);

   try (FileWriter fw = new FileWriter(file)) {
      String lineSep = System.lineSeparator();
      fw.write("function SpawnPoints()" + lineSep);
      fw.write("\treturn {" + lineSep);

      for (SpawnRegions.Profession profession : professions) {
         fw.write("\t\t" + this.fmtKey(profession.name) + " = {" + lineSep);

         for (SpawnRegions.Point pt : profession.points) {
            fw.write("\t\t\t{ posX = " + pt.posX + ", posY = " + pt.posY + ", posZ = " + pt.posZ + " }," + lineSep);
         }

         fw.write("\t\t}," + lineSep);
      }

      fw.write("\t}" + lineSep);
      fw.write("end" + System.lineSeparator());
      return true;
   } catch (Exception ex) {
      DebugType.General.printException(ex, LogSeverity.Error);
      return false;
   }
}
```

even me, yes, me bloop can see the vulnerability here, and i've barley coded a program in java in my entire life, the path is COMPLETELY unvalidated, meaning i can write files of any file extension anywhere with any content *(kinda, look below!)*.

## The problem: fmtKey and parseProfessionsTable

As you've saw before the call of `savePointsFile` a function called `parseProfessionsTable` is called on our input before-hand, sadly this method *does* modify our contents, as we've noted the contents are a table rather than like a string, aswell as the spawnregions point loop you see there.

However, by using a second vulnerability in `fmtKey` we can bypass this constraint.

```java
private String fmtKey(String s) {
   if (s.contains("\\")) { s = s.replace("\\", "\\\\"); }
   if (s.contains("\"")) { s = s.replace("\"", "\\\""); }
   if (s.contains(" ") || s.contains("\\")) { s = "\"" + s + "\""; }
   return s.startsWith("\"") ? "[" + s + "]" : s;
}
```

The vulnerability here is that this function does not take into account of newlines, meaning we can now fully control what the file contains.

## Achieving Remote Code Execution

The easiest way to achieve RCE in something like this is writing an executable file in the startup folder on windows.

So next time the user restarts their computer Windows will automatically execute whatever is in said folder.

Calling `saveSpawnPointsFile` with a path of `..\\..\\AppData\\Roaming\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\payload.bat` successfully writes a .bat file at the start-up folder.

<img width="982" height="252" alt="image" src="https://github.com/user-attachments/assets/973d6d13-f86f-49eb-acc7-5e5d899e2d0c" />

A quick peep at our .bat file can verify that our newline trick has worked.

<img width="653" height="266" alt="image" src="https://github.com/user-attachments/assets/97971a39-90cd-4168-9bb6-88e7abd20819" />

Luckily for us, even though this contains invalid syntax the .bat file will continue to execute anyway!

## Video

After publishing the mod privately to the workshop, I was able to demonstrate RCE in a VM on video. :D

<img width="770" height="338" alt="image" src="https://github.com/user-attachments/assets/18d2f0c5-a913-4a09-b17e-f358b018857e" />


https://github.com/user-attachments/assets/275e178c-606f-4c06-b615-905e248695e5

## Diff + Outro

You've probably asked by now September??? that was ages ago!! (*i actually have an explanation for this*)

To put it short **I FUCKING FORGOT THIS ISSUE EVER EXISTED FOR AWHILE.** I got busy with other things :( !

I got reminded of this issue when I was stalking someone's discord profile and saw they played project zomboid (*lol*)

Also, I asked a clanker to generate a code diff before and after the patch so here's that if you want it!



## `ServerSettings.java`

```diff
--- a/zombie/network/ServerSettings.java
+++ b/zombie/network/ServerSettings.java
@@ -3,13 +3,14 @@ package zombie.network;
 import java.io.File;
 import java.util.ArrayList;
 import se.krka.kahlua.vm.KahluaTable;
+import zombie.FileRoot;
 import zombie.SandboxOptions;
 import zombie.UsedFromLua;
-import zombie.ZomboidFileSystem;
 import zombie.core.Translator;
 import zombie.core.logger.ExceptionLogger;
 import zombie.debug.DebugType;
 import zombie.profanity.ProfanityFilter;
+import zombie.scripting.FileName;
 import zombie.util.StringUtils;
 
 @UsedFromLua
@@ -23,9 +24,9 @@ public class ServerSettings {
    private final String errorMsg;
 
    public ServerSettings(String name) {
-      ZomboidFileSystem.instance.validatePrefix(name);
-      this.name = name;
-      String error = ProfanityFilter.getInstance().validateString(name, true, true, true);
+      String nameSanitized = FileName.sanitize(name);
+      this.name = nameSanitized;
+      String error = ProfanityFilter.getInstance().validateString(nameSanitized, true, true, true);
       this.valid = StringUtils.isNullOrEmpty(error);
       this.errorMsg = this.valid ? null : Translator.getText("UI_BadWordCheck", error);
    }
@@ -48,12 +49,12 @@ public class ServerSettings {
       this.sandboxOptions.loadServerLuaFile(this.name);
       this.sandboxOptions.loadServerZombiesFile(this.name);
       SpawnRegions sr = new SpawnRegions();
-      this.spawnRegions = sr.loadRegionsFile(ServerSettingsManager.instance.getNameInSettingsFolder(this.name + "_spawnregions.lua"));
+      this.spawnRegions = sr.loadRegionsFile(FileRoot.SERVER.resolveName(this.name + "_spawnregions.lua"));
       if (this.spawnRegions == null) {
          this.spawnRegions = sr.getDefaultServerRegions();
       }
 
-      this.spawnPoints = sr.loadPointsFile(ServerSettingsManager.instance.getNameInSettingsFolder(this.name + "_spawnpoints.lua"));
+      this.spawnPoints = sr.loadPointsFile(FileRoot.SERVER.resolveName(this.name + "_spawnpoints.lua"));
       return true;
    }
 
@@ -65,11 +66,11 @@ public class ServerSettings {
       this.serverOptions.saveServerTextFile(this.name);
       this.sandboxOptions.saveServerLuaFile(this.name);
       if (this.spawnRegions != null) {
-         new SpawnRegions().saveRegionsFile(ServerSettingsManager.instance.getNameInSettingsFolder(this.name + "_spawnregions.lua"), this.spawnRegions);
+         new SpawnRegions().saveRegionsFile(FileRoot.SERVER.resolveName(this.name + "_spawnregions.lua"), this.spawnRegions);
       }
 
       if (this.spawnPoints != null) {
-         new SpawnRegions().savePointsFile(ServerSettingsManager.instance.getNameInSettingsFolder(this.name + "_spawnpoints.lua"), this.spawnPoints);
+         new SpawnRegions().savePointsFile(FileRoot.SERVER.resolveName(this.name + "_spawnpoints.lua"), this.spawnPoints);
       }
 
       this.tryDeleteFile(this.name + "_zombies.ini");
@@ -78,9 +79,9 @@ public class ServerSettings {
 
    private boolean tryDeleteFile(String fileName) {
       try {
-         File file = new File(ServerSettingsManager.instance.getNameInSettingsFolder(fileName));
+         File file = new File(FileRoot.SERVER.resolveName(fileName));
          if (file.exists()) {
-            DebugType.DetailedInfo.trace("deleting " + file.getAbsolutePath());
+            DebugType.DetailedInfo.println("deleting " + file.getAbsolutePath());
             file.delete();
          }
 
@@ -115,7 +116,7 @@ public class ServerSettings {
          }
       }
 
-      copy.name = newName;
+      copy.name = FileName.sanitize(newName);
       copy.saveFiles();
       return true;
    }
@@ -135,7 +136,7 @@ public class ServerSettings {
          }
       }
 
-      this.name = newName;
+      this.name = FileName.sanitize(newName);
       this.saveFiles();
       return true;
    }
@@ -185,14 +186,22 @@ public class ServerSettings {
       this.spawnRegions.remove(index);
    }
 
+   private static String spawnPointsFileInSettingsFolder(String file) {
+      if (StringUtils.isNullOrWhitespace(file)) {
+         throw new IllegalArgumentException("Invalid spawn points file: %s".formatted(file));
+      } else {
+         return FileRoot.SERVER.resolve(file);
+      }
+   }
+
    public KahluaTable loadSpawnPointsFile(String file) {
       SpawnRegions sr = new SpawnRegions();
-      return sr.loadPointsTable(ServerSettingsManager.instance.getNameInSettingsFolder(file));
+      return sr.loadPointsTable(spawnPointsFileInSettingsFolder(file));
    }
 
    public boolean saveSpawnPointsFile(String file, KahluaTable professionsTable) {
       SpawnRegions sr = new SpawnRegions();
-      return sr.savePointsTable(ServerSettingsManager.instance.getNameInSettingsFolder(file), professionsTable);
+      return sr.savePointsTable(spawnPointsFileInSettingsFolder(file), professionsTable);
    }
 
    public boolean isValid() {
```

## `SpawnRegions.java`

```diff
--- a/zombie/network/SpawnRegions.java
+++ b/zombie/network/SpawnRegions.java
@@ -9,9 +9,11 @@ import java.nio.file.Files;
 import java.nio.file.Path;
 import java.nio.file.DirectoryStream.Filter;
 import java.util.ArrayList;
+import java.util.regex.Pattern;
 import se.krka.kahlua.vm.KahluaTable;
 import se.krka.kahlua.vm.KahluaTableIterator;
 import se.krka.kahlua.vm.LuaClosure;
+import zombie.HiddenFromLua;
 import zombie.ZomboidFileSystem;
 import zombie.Lua.LuaManager;
 import zombie.debug.DebugLog;
@@ -20,6 +22,8 @@ import zombie.debug.LogSeverity;
 import zombie.scripting.objects.CharacterProfession;
 
 public class SpawnRegions {
+   private static final Pattern LUA_IDENTIFIER = Pattern.compile("[A-Za-z_][A-Za-z0-9_]*");
+
    private SpawnRegions.Region parseRegionTable(KahluaTable regionTable) {
       Object name = regionTable.rawget("name");
       Object file = regionTable.rawget("file");
@@ -108,7 +112,9 @@ public class SpawnRegions {
       }
    }
 
+   @HiddenFromLua
    public ArrayList<SpawnRegions.Region> loadRegionsFile(String fileName) {
+      ZomboidFileSystem.instance.validatePrefix(fileName);
       File file = new File(fileName);
       if (!file.exists()) {
          return null;
@@ -146,34 +152,47 @@ public class SpawnRegions {
    }
 
    private String fmtKey(String s) {
-      if (s.contains("\\")) {
-         s = s.replace("\\", "\\\\");
-      }
-
-      if (s.contains("\"")) {
-         s = s.replace("\"", "\\\"");
-      }
-
-      if (s.contains(" ") || s.contains("\\")) {
-         s = "\"" + s + "\"";
-      }
-
-      return s.startsWith("\"") ? "[" + s + "]" : s;
+      return LUA_IDENTIFIER.matcher(s).matches() ? s : "[" + this.fmtValue(s) + "]";
    }
 
    private String fmtValue(String s) {
-      if (s.contains("\\")) {
-         s = s.replace("\\", "\\\\");
-      }
-
-      if (s.contains("\"")) {
-         s = s.replace("\"", "\\\"");
+      StringBuilder sb = new StringBuilder(s.length() + 2);
+      sb.append('"');
+
+      for (int i = 0; i < s.length(); i++) {
+         char c = s.charAt(i);
+         switch (c) {
+            case '\t':
+               sb.append("\\t");
+               break;
+            case '\n':
+               sb.append("\\n");
+               break;
+            case '\r':
+               sb.append("\\r");
+               break;
+            case '"':
+               sb.append("\\\"");
+               break;
+            case '\\':
+               sb.append("\\\\");
+               break;
+            default:
+               if (c < ' ') {
+                  sb.append(String.format("\\%03d", Integer.valueOf(c)));
+               } else {
+                  sb.append(c);
+               }
+         }
       }
 
-      return "\"" + s + "\"";
+      sb.append('"');
+      return sb.toString();
    }
 
+   @HiddenFromLua
    public boolean saveRegionsFile(String fileName, ArrayList<SpawnRegions.Region> regions) {
+      ZomboidFileSystem.instance.validatePrefix(fileName);
       File file = new File(fileName);
       DebugLog.log("writing " + fileName);
 
@@ -215,7 +234,9 @@ public class SpawnRegions {
       }
    }
 
+   @HiddenFromLua
    public ArrayList<SpawnRegions.Profession> loadPointsFile(String fileName) {
+      ZomboidFileSystem.instance.validatePrefix(fileName);
       File file = new File(fileName);
       if (!file.exists()) {
          return null;
@@ -240,7 +261,9 @@ public class SpawnRegions {
       }
    }
 
+   @HiddenFromLua
    public boolean savePointsFile(String fileName, ArrayList<SpawnRegions.Profession> professions) {
+      ZomboidFileSystem.instance.validatePrefix(fileName);
       File file = new File(fileName);
       DebugLog.log("writing " + fileName);
 
@@ -268,6 +291,7 @@ public class SpawnRegions {
       }
    }
 
+   @HiddenFromLua
    public KahluaTable loadPointsTable(String fileName) {
       ArrayList<SpawnRegions.Profession> professions = this.loadPointsFile(fileName);
       if (professions == null) {
@@ -295,6 +319,7 @@ public class SpawnRegions {
       return professionsTable;
    }
 
+   @HiddenFromLua
    public boolean savePointsTable(String fileName, KahluaTable professionsTable) {
       ArrayList<SpawnRegions.Profession> professions = this.parseProfessionsTable(professionsTable);
       return professions != null ? this.savePointsFile(fileName, professions) : false;
```

## `FileRoot.java` (new file in the patch!)

```diff
--- /dev/null
+++ b/zombie/FileRoot.java
@@ -0,0 +1,105 @@
+package zombie;
+
+import java.nio.file.InvalidPathException;
+import java.nio.file.Path;
+import java.util.function.Supplier;
+import zombie.Lua.LuaManager;
+
+public enum FileRoot {
+   USER_DATA(() -> ZomboidFileSystem.instance.getCacheDir()),
+   SERVER(() -> ZomboidFileSystem.instance.getCacheDirSub("Server")),
+   DATABASE(() -> ZomboidFileSystem.instance.getCacheDirSub("db")),
+   SANDBOX_PRESETS(LuaManager::getSandboxCacheDir),
+   SCREENSHOTS(() -> ZomboidFileSystem.instance.getScreenshotDir()),
+   WORKSHOP_STAGING(USER_DATA, "Workshop"),
+   SAVES(() -> ZomboidFileSystem.instance.getSaveDir()),
+   GAME_MODE_SAVES(() -> ZomboidFileSystem.instance.getGameModeCacheDir()),
+   CURRENT_SAVE(() -> ZomboidFileSystem.instance.getCurrentSaveDir()),
+   GAME_SANDBOX_PRESETS(() -> ZomboidFileSystem.instance.getMediaPath("lua/shared/Sandbox"));
+
+   private final Supplier<String> directory;
+
+   FileRoot(final Supplier<String> directory) {
+      this.directory = directory;
+   }
+
+   FileRoot(final FileRoot parent, final String folder) {
+      this(() -> parent.directory().resolve(folder).toString());
+   }
+
+   public Path directory() {
+      return Path.of(this.directory.get());
+   }
+
+   public String resolve(String path) {
+      String resolved = this.resolveOrNull(path);
+      if (resolved == null) {
+         throw new FileRoot.Refused(this, path);
+      } else {
+         return resolved;
+      }
+   }
+
+   public String resolveOrNull(String path) {
+      return inside(this.directory(), path);
+   }
+
+   public String resolveName(String name) {
+      String resolved = this.resolveNameOrNull(name);
+      if (resolved == null) {
+         throw new FileRoot.Refused(this, name);
+      } else {
+         return resolved;
+      }
+   }
+
+   public String resolveNameOrNull(String name) {
+      return insideName(this.directory(), name);
+   }
+
+   static String insideName(Path directory, String name) {
+      return ZomboidFileSystem.isPlainFolderName(name) ? inside(directory, name) : null;
+   }
+
+   static String inside(Path directory, String path) {
+      Path resolved = absolute(directory, path);
+      return resolved != null && fold(resolved).startsWith(fold(directory.toAbsolutePath().normalize())) ? resolved.toString() : null;
+   }
+
+   private static Path absolute(Path directory, String value) {
+      if (value != null) {
+         try {
+            Path path = Path.of(value);
+            if (path.isAbsolute() || path.getRoot() == null) {
+               return directory.toAbsolutePath().resolve(path).normalize();
+            }
+         } catch (InvalidPathException var3) {
+         }
+      }
+
+      return null;
+   }
+
+   private static Path fold(Path path) {
+      return Path.of(path.toString().toLowerCase());
+   }
+
+   public static final class Refused extends IllegalArgumentException {
+      private final FileRoot root;
+      private final String value;
+
+      private Refused(FileRoot root, String value) {
+         super("\"%s\" is not a file or folder in %s".formatted(value, root));
+         this.root = root;
+         this.value = value;
+      }
+
+      public FileRoot getRoot() {
+         return this.root;
+      }
+
+      public String getValue() {
+         return this.value;
+      }
+   }
+}
```
## Timeline

September 27th - Found and attempted contact over Discord.

September 29th - Attempt contact over their Fourms, vulnerability was made aware of during this time.


October 26th - Probably patched in https://theindiestone.com/forums/topic/102705-4222-patch-notes/


