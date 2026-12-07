package com.github.dart_lang.jnigen.apisummarizer.util;

import static com.github.dart_lang.jnigen.apisummarizer.util.ExceptionUtil.wrapCheckedException;

import java.io.*;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;
import java.util.function.BiFunction;
import java.util.function.Function;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.stream.Collectors;
import java.util.zip.ZipEntry;
import javax.tools.JavaFileObject;
import javax.tools.StandardJavaFileManager;

public class ClassFinder {
  // If class is A$B$C, simpleName can be B$C or A$B$C. Doesn't matter much, because
  // A can't be anonymous class.
  private static boolean isNonAnonymousNestedClassName(String simpleName) {
    String[] nestedParts = simpleName.split("\\$");
    return Arrays.stream(nestedParts).allMatch(part -> part.matches("[a-zA-Z_][a-zA-Z0-9_]*"));
  }

  public static boolean isNestedClassOf(String pathString, String fqnWithSlashes, String suffix) {
    var fqnWithSlashesDollarSign = fqnWithSlashes + "$";
    if (!pathString.startsWith(fqnWithSlashesDollarSign) || !pathString.endsWith(suffix)) {
      return false;
    }
    String nested =
        pathString.substring(
            fqnWithSlashesDollarSign.length(), pathString.length() - suffix.length());
    return isNonAnonymousNestedClassName(nested);
  }

  private static boolean isNonAnonymousClassFullPath(String path) {
    String[] pathParts = path.split("[/\\\\]");
    String simpleNameWithExt = pathParts[pathParts.length - 1];
    int extIndex = simpleNameWithExt.indexOf('.');
    assert extIndex != -1 : "Should've passed full path with extension to this method";
    String simpleName = simpleNameWithExt.substring(0, extIndex);
    return isNonAnonymousNestedClassName(simpleName);
  }

  // Finds [fqn] and its children with [suffix] in [entries].
  public static Optional<List<String>> findClassAndChildren(
      TreeSet<String> entries, String fqn, String sep, String suffix) {
    String fqnWithSlashes = fqn.replace(".", sep);
    String fqnWithSlashesSuffix = fqnWithSlashes + suffix;
    String fqnWithSlashesSlash = fqnWithSlashes + sep;
    String fqnWithSlashesDollarSign = fqnWithSlashes + "$";
    if (entries.contains(fqnWithSlashesSuffix)) {
      List<String> classes = new ArrayList<>();
      // Add nested classes first, because they're alphabetically first
      entries.tailSet(fqnWithSlashesDollarSign).stream()
          .takeWhile(entry -> entry.startsWith(fqnWithSlashesDollarSign))
          // Note: filter comes after takeWhile, because it can filter out additional elements
          // eg: Class$1 - but there may be valid nested classes after Class$1.
          .filter(entry -> isNestedClassOf(entry, fqnWithSlashes, suffix))
          .forEach(classes::add);
      classes.add(fqnWithSlashesSuffix);
      return Optional.of(classes);
    }
    // consider fqnWithSlashes as a directory
    List<String> children =
        entries.tailSet(fqnWithSlashesSlash).stream()
            // takeWhile instead of filter - the difference is O(log n + k) instead of O(n)
            // so always use takeWhile when doing a treeSet subset stream.
            .takeWhile(entry -> entry.startsWith(fqnWithSlashesSlash))
            .filter(entry -> entry.endsWith(suffix))
            .filter(ClassFinder::isNonAnonymousClassFullPath)
            .collect(Collectors.toList());
    return children.isEmpty() ? Optional.empty() : Optional.of(children);
  }

  private static List<String> unclaimed(
      Map<String, Set<String>> claimed, String fqn, List<String> paths, String sep) {
    var seen = claimed.computeIfAbsent(fqn, k -> new HashSet<>());
    return paths.stream()
        .filter(path -> seen.add(path.replace(sep, "/")))
        .collect(Collectors.toList());
  }

  public static <E> int findFilesInPath(
      Map<String, List<E>> classes,
      Map<String, Set<String>> claimed,
      String searchLocation,
      String suffix,
      Function<List<Path>, List<E>> mapper) {
    Path searchPath = Path.of(searchLocation);

    TreeSet<String> filePaths;
    try (var walk = Files.walk(searchPath)) {
      filePaths =
          walk.map(searchPath::relativize)
              .map(Path::toString)
              .collect(Collectors.toCollection(TreeSet::new));
    } catch (IOException e) {
      throw new RuntimeException(e);
    }

    int found = 0;
    for (var className : classes.keySet()) {
      var resultPaths = findClassAndChildren(filePaths, className, File.separator, suffix);
      if (resultPaths.isEmpty()) {
        continue;
      }
      var fullPaths =
          unclaimed(claimed, className, resultPaths.get(), File.separator).stream()
              .map(searchPath::resolve)
              .collect(Collectors.toList());
      classes.computeIfAbsent(className, k -> new ArrayList<>()).addAll(mapper.apply(fullPaths));
      found += fullPaths.size();
    }
    return found;
  }

  public static <E> int findFilesInJar(
      Map<String, List<E>> classes,
      Map<String, Set<String>> claimed,
      JarFile jar,
      String suffix,
      BiFunction<JarFile, List<ZipEntry>, List<E>> mapper) {

    // It appears JAR file entries are always separated by "/"
    var jarSeparator = "/";
    var entryNames =
        jar.stream().map(JarEntry::getName).collect(Collectors.toCollection(TreeSet::new));
    int found = 0;
    for (var fqn : classes.keySet()) {
      var resultPaths = findClassAndChildren(entryNames, fqn, jarSeparator, suffix);
      if (resultPaths.isEmpty()) {
        continue;
      }
      var jarEntries =
          unclaimed(claimed, fqn, resultPaths.get(), jarSeparator).stream()
              .map(jar::getEntry)
              .collect(Collectors.toList());
      classes.computeIfAbsent(fqn, k -> new ArrayList<>()).addAll(mapper.apply(jar, jarEntries));
      found += jarEntries.size();
    }
    return found;
  }

  public static <T> void find(
      Map<String, List<T>> classes,
      List<String> searchPaths,
      String suffix,
      Function<List<Path>, List<T>> fileMapper,
      BiFunction<JarFile, List<ZipEntry>, List<T>> entryMapper) {
    Map<String, Set<String>> claimed = new HashMap<>();
    for (var searchPath : searchPaths) {
      File searchFile = new File(searchPath);
      int found;
      if (searchFile.isDirectory()) {
        found = findFilesInPath(classes, claimed, searchPath, suffix, fileMapper);
      } else if (searchFile.isFile() && searchPath.endsWith(".jar")) {
        var jarFile = wrapCheckedException(JarFile::new, searchPath);
        found = findFilesInJar(classes, claimed, jarFile, suffix, entryMapper);
        if (found == 0) {
          wrapCheckedException(jarFile::close);
        }
      } else {
        Log.warning("Skipping %s: not a directory or a .jar file", searchPath);
        continue;
      }
      if (found == 0) {
        Log.warning("No %s files for the requested classes in %s", suffix, searchPath);
      } else {
        Log.info("Found %d %s files in %s", found, suffix, searchPath);
      }
    }
  }

  private static List<JavaFileObject> getJavaFileObjectsFromFiles(
      List<Path> paths, StandardJavaFileManager fm) {
    var result = new ArrayList<JavaFileObject>();
    var files = StreamUtil.map(paths, Path::toFile);
    fm.getJavaFileObjectsFromFiles(files).forEach(result::add);
    return result;
  }

  private static List<JavaFileObject> getJavaFileObjectsFromJar(
      JarFile jarFile, List<ZipEntry> entries) {
    return StreamUtil.map(entries, (entry) -> new JarEntryFileObject(jarFile, entry));
  }

  private static List<InputStream> getInputStreamProvidersFromFiles(List<Path> files) {
    return StreamUtil.map(
        files,
        (path) -> {
          try {
            return new FileInputStream(path.toFile());
          } catch (FileNotFoundException e) {
            throw new RuntimeException(e);
          }
        });
  }

  private static List<InputStream> getInputStreamProvidersFromJar(
      JarFile jarFile, List<ZipEntry> entries) {
    return StreamUtil.map(
        entries,
        entry -> {
          try {
            return jarFile.getInputStream(entry);
          } catch (IOException e) {
            throw new RuntimeException(e);
          }
        });
  }

  public static void findJavaSources(
      Map<String, List<JavaFileObject>> classes,
      List<String> searchPaths,
      StandardJavaFileManager fm) {
    find(
        classes,
        searchPaths,
        ".java",
        files -> getJavaFileObjectsFromFiles(files, fm),
        ClassFinder::getJavaFileObjectsFromJar);
  }

  public static void findJavaClasses(
      Map<String, List<InputStream>> classes, List<String> searchPaths) {
    find(
        classes,
        searchPaths,
        ".class",
        ClassFinder::getInputStreamProvidersFromFiles,
        ClassFinder::getInputStreamProvidersFromJar);
  }
}
