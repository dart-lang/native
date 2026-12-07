package com.github.dart_lang.jnigen.apisummarizer;

import static com.github.dart_lang.jnigen.apisummarizer.util.ClassFinder.findClassAndChildren;
import static com.github.dart_lang.jnigen.apisummarizer.util.ClassFinder.isNestedClassOf;
import static org.junit.Assert.*;

import com.github.dart_lang.jnigen.apisummarizer.util.ClassFinder;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;
import java.util.jar.JarEntry;
import java.util.jar.JarOutputStream;
import java.util.stream.Collectors;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

public class ClassFinderTest {
  @Test
  public void testNestedClassCheck() {
    assertTrue(
        "Single nested class",
        isNestedClassOf("com/abc/Class$Nested.class", "com/abc/Class", ".class"));
    assertTrue(
        "Nested twice",
        isNestedClassOf("com/abc/Class$Nested$Twice.class", "com/abc/Class", ".class"));
    assertTrue(
        "Single nested class - backslash separator",
        isNestedClassOf("com\\abc\\Class$Nested.class", "com\\abc\\Class", ".class"));
    assertFalse(
        "Anon inner class", isNestedClassOf("com/abc/Class$1.class", "com/abc/Class", ".class"));
    assertFalse(
        "Anon inner class inside nested class",
        isNestedClassOf("com/abc/Class$Nested$1.class", "com/abc/Class", ".class"));
    assertFalse(
        "Different class name",
        isNestedClassOf("com/abc/AClass$Nested.class", "com/abc/Class", ".class"));
  }

  private Optional<List<String>> pathListOf(String sep, String... paths) {
    List<String> pathList =
        Arrays.stream(paths).map(path -> path.replace("/", sep)).collect(Collectors.toList());
    return Optional.of(pathList);
  }

  @Test
  public void testFindChildren() {
    TreeSet<String> entriesWithSlash =
        new TreeSet<>(
            List.of(
                "random/os/App.class",
                "random/os/App$1.class",
                "random/os/App$1$3.class",
                "random/os/Process.class",
                "random/os/Process$Fork.class",
                "random/os/Process$Fork$1.class",
                "random/os/Process$Fork$A$B$C$2.class",
                "random/widget/Dialog.class",
                "random/widget/Dialog$Button.class",
                "random/widget/Dialog$Button$2.class",
                "random/widget/Dialog$Button$Color.class",
                "random/widget/Dialogue$Button.class",
                "random/time/Clock.class",
                "random/time/Clock$1.class",
                "random/time/Calendar.class",
                "random/time/Calendar$Month$1.class",
                "random/time/Calendar$Month.class"));
    TreeSet<String> entriesWithBackslash =
        entriesWithSlash.stream()
            .map(x -> x.replace('/', '\\'))
            .collect(Collectors.toCollection(TreeSet::new));
    Map<String, TreeSet<String>> bySeparater =
        Map.of("/", entriesWithSlash, "\\", entriesWithBackslash);

    for (var sep : bySeparater.keySet()) {
      var entries = bySeparater.get(sep);
      assertEquals(
          pathListOf(sep, "random/os/Process$Fork.class", "random/os/Process.class"),
          findClassAndChildren(entries, "random.os.Process", sep, ".class"));
      assertEquals(
          pathListOf(
              sep,
              "random/time/Calendar$Month.class",
              "random/time/Calendar.class",
              "random/time/Clock.class"),
          findClassAndChildren(entries, "random.time", sep, ".class"));
      assertEquals(
          pathListOf(
              sep,
              "random/widget/Dialog$Button$Color.class",
              "random/widget/Dialog$Button.class",
              "random/widget/Dialog.class"),
          findClassAndChildren(entries, "random.widget.Dialog", sep, ".class"));
      assertEquals(
          pathListOf(sep, "random/os/App.class"),
          findClassAndChildren(entries, "random.os.App", sep, ".class"));
      assertEquals(
          pathListOf(sep, "random/os/App.class"),
          findClassAndChildren(entries, "random.os.App", sep, ".class"));
    }
  }

  @Rule public TemporaryFolder temp = new TemporaryFolder();

  private String dirRoot(String name, String... classFiles) throws IOException {
    var root = temp.newFolder(name).toPath();
    for (var classFile : classFiles) {
      var path = root.resolve(classFile);
      Files.createDirectories(path.getParent());
      Files.writeString(path, name);
    }
    return root.toString();
  }

  private String jarRoot(String name, String... classFiles) throws IOException {
    var jar = new File(temp.getRoot(), name + ".jar");
    try (var out = new JarOutputStream(new FileOutputStream(jar))) {
      for (var classFile : classFiles) {
        out.putNextEntry(new JarEntry(classFile));
        out.write(name.getBytes());
        out.closeEntry();
      }
    }
    return jar.getPath();
  }

  private Map<String, List<String>> find(String fqn, String... roots) {
    Map<String, List<String>> classes = new LinkedHashMap<>();
    classes.put(fqn, null);
    ClassFinder.find(
        classes,
        List.of(roots),
        ".class",
        paths -> paths.stream().map(this::label).collect(Collectors.toList()),
        (jar, entries) ->
            entries.stream()
                .map(entry -> new File(jar.getName()).getName() + ":" + entry.getName())
                .collect(Collectors.toList()));
    return classes;
  }

  private String label(Path path) {
    var root = temp.getRoot().toPath().relativize(path);
    return root.getName(0)
        + ":"
        + root.subpath(1, root.getNameCount()).toString().replace('\\', '/');
  }

  @Test
  public void packageSplitAcrossDirectoriesIsMerged() throws IOException {
    var java = dirRoot("java", "com/example/A.class");
    var kotlin = dirRoot("kotlin", "com/example/B.class", "com/example/B$Inner.class");
    assertEquals(
        List.of(
            "java:com/example/A.class",
            "kotlin:com/example/B$Inner.class",
            "kotlin:com/example/B.class"),
        find("com.example", java, kotlin).get("com.example"));
  }

  @Test
  public void duplicateClassKeepsFirstRoot() throws IOException {
    var first = dirRoot("first", "com/example/A.class");
    var second = dirRoot("second", "com/example/A.class", "com/example/B.class");
    var jar = jarRoot("lib", "com/example/A.class", "com/example/C.class");
    assertEquals(
        List.of(
            "first:com/example/A.class",
            "second:com/example/B.class",
            "lib.jar:com/example/C.class"),
        find("com.example", first, second, jar).get("com.example"));
    assertEquals(
        List.of(
            "lib.jar:com/example/A.class",
            "lib.jar:com/example/C.class",
            "second:com/example/B.class"),
        find("com.example", jar, second).get("com.example"));
  }

  @Test
  public void singleClassFoundInLaterRoot() throws IOException {
    var empty = dirRoot("empty", "org/other/X.class");
    var later = dirRoot("later", "com/example/A.class");
    assertEquals(
        List.of("later:com/example/A.class"),
        find("com.example.A", empty, later).get("com.example.A"));
    assertNull(find("com.missing", empty, later, temp.getRoot() + "/absent").get("com.missing"));
  }
}
