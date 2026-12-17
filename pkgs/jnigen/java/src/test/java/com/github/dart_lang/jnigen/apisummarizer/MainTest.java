// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

package com.github.dart_lang.jnigen.apisummarizer;

import static org.junit.Assert.*;

import com.github.dart_lang.jnigen.apisummarizer.doclet.SummarizerDoclet;
import com.github.dart_lang.jnigen.apisummarizer.util.ClassFinder;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.jar.JarEntry;
import java.util.jar.JarOutputStream;
import javax.tools.JavaFileObject;
import javax.tools.StandardJavaFileManager;
import javax.tools.StandardLocation;
import javax.tools.ToolProvider;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

public class MainTest {
  @Rule public TemporaryFolder tempFolder = new TemporaryFolder();

  private static final String BROKEN_MODULE_INFO =
      "module com.example.broken {\n  requires nonexistent.missing.module;\n}\n";

  private static final String SAMPLE_CLASS =
      "package com.example;\npublic class Sample {\n  public int value() { return 42; }\n}\n";

  @Test
  public void testRunDocletIgnoresModuleInfoInSourceDirectory() throws Exception {
    Path sourceDir = tempFolder.newFolder("src").toPath();
    Files.writeString(sourceDir.resolve("module-info.java"), BROKEN_MODULE_INFO);
    Path pkgDir = sourceDir.resolve("com/example");
    Files.createDirectories(pkgDir);
    Path sampleFile = pkgDir.resolve("Sample.java");
    Files.writeString(sampleFile, SAMPLE_CLASS);

    var javaDoc = ToolProvider.getSystemDocumentationTool();
    var fileManager = javaDoc.getStandardFileManager(null, null, null);
    var fileObjects =
        List.of(fileManager.getJavaFileObjects(sampleFile.toFile()).iterator().next());

    var options = new SummarizerOptions();
    options.sourcePath = sourceDir.toString();
    options.useModules = false;

    SummarizerDoclet.classes = null;
    var classes = Main.runDoclet(javaDoc, fileObjects, options);

    assertNotNull(classes);
    assertTrue(classes.containsKey("com.example.Sample"));
  }

  @Test
  public void testRunDocletIgnoresModuleInfoInSourcesJar() throws Exception {
    File jarFile = tempFolder.newFile("sample-sources.jar");
    try (var jar = new JarOutputStream(new FileOutputStream(jarFile))) {
      jar.putNextEntry(new JarEntry("module-info.java"));
      jar.write(BROKEN_MODULE_INFO.getBytes(StandardCharsets.UTF_8));
      jar.closeEntry();

      jar.putNextEntry(new JarEntry("com/example/Sample.java"));
      jar.write(SAMPLE_CLASS.getBytes(StandardCharsets.UTF_8));
      jar.closeEntry();
    }

    var javaDoc = ToolProvider.getSystemDocumentationTool();
    var sourceClasses = new LinkedHashMap<String, List<JavaFileObject>>();
    sourceClasses.put("com.example.Sample", null);
    ClassFinder.findJavaSources(
        sourceClasses,
        List.of(jarFile.getAbsolutePath()),
        javaDoc.getStandardFileManager(null, null, null));
    var fileObjects = sourceClasses.get("com.example.Sample");
    assertNotNull(fileObjects);

    var options = new SummarizerOptions();
    options.sourcePath = jarFile.getAbsolutePath();
    options.useModules = false;

    SummarizerDoclet.classes = null;
    var classes = Main.runDoclet(javaDoc, fileObjects, options);

    assertNotNull(classes);
    assertTrue(classes.containsKey("com.example.Sample"));
  }

  @Test
  public void testRunDocletResolvesSourcePathAndClassPathDependencies() throws Exception {
    // Compile a dependency class placed exclusively on --class-path.
    Path depSrcDir = tempFolder.newFolder("dep-src").toPath();
    Path depClassesDir = tempFolder.newFolder("dep-classes").toPath();
    Path depPkgDir = depSrcDir.resolve("com/dep");
    Files.createDirectories(depPkgDir);
    Path depSource = depPkgDir.resolve("ClassPathDep.java");
    Files.writeString(
        depSource,
        "package com.dep;\npublic class ClassPathDep {\n  public int id() { return 1; }\n}\n");

    var compiler = ToolProvider.getSystemJavaCompiler();
    assertNotNull(compiler);
    assertEquals(
        0, compiler.run(null, null, null, "-d", depClassesDir.toString(), depSource.toString()));

    // Place a broken module-info.java, a source-path-only dependency, and Consumer in sourceDir.
    Path sourceDir = tempFolder.newFolder("app-src").toPath();
    Files.writeString(sourceDir.resolve("module-info.java"), BROKEN_MODULE_INFO);
    Path pkgDir = sourceDir.resolve("com/example");
    Files.createDirectories(pkgDir);
    Files.writeString(
        pkgDir.resolve("SourcePathDep.java"),
        "package com.example;\npublic class SourcePathDep {}\n");
    Path consumerFile = pkgDir.resolve("Consumer.java");
    Files.writeString(
        consumerFile,
        "package com.example;\n"
            + "import com.dep.ClassPathDep;\n"
            + "public class Consumer {\n"
            + "  public SourcePathDep getSourceDep() { return null; }\n"
            + "  public ClassPathDep getClassPathDep() { return null; }\n"
            + "}\n");

    var javaDoc = ToolProvider.getSystemDocumentationTool();
    var fileManager = javaDoc.getStandardFileManager(null, null, null);
    var fileObjects =
        List.of(fileManager.getJavaFileObjects(consumerFile.toFile()).iterator().next());

    var options = new SummarizerOptions();
    options.sourcePath = sourceDir.toString();
    options.classPath = depClassesDir.toString();
    options.useModules = false;

    SummarizerDoclet.classes = null;
    var classes = Main.runDoclet(javaDoc, fileObjects, options);

    assertNotNull(classes);
    assertTrue(classes.containsKey("com.example.Consumer"));
    var consumer = classes.get("com.example.Consumer");
    var methodReturnTypes = new LinkedHashMap<String, String>();
    for (var method : consumer.methods) {
      methodReturnTypes.put(method.name, method.returnType.shorthand);
    }
    assertEquals("com.example.SourcePathDep", methodReturnTypes.get("getSourceDep"));
    assertEquals("com.dep.ClassPathDep", methodReturnTypes.get("getClassPathDep"));
  }

  @Test
  public void testIgnoreModuleInfoFileManagerIsStandardAndAppliesLocations() throws Exception {
    Path sourceDir = tempFolder.newFolder("fm-src").toPath();
    Path classDir = tempFolder.newFolder("fm-classes").toPath();
    Files.writeString(sourceDir.resolve("module-info.java"), BROKEN_MODULE_INFO);
    Path pkgDir = sourceDir.resolve("com/example");
    Files.createDirectories(pkgDir);
    Files.writeString(pkgDir.resolve("Sample.java"), SAMPLE_CLASS);

    var javaDoc = ToolProvider.getSystemDocumentationTool();
    var standardFileManager = javaDoc.getStandardFileManager(null, null, null);
    Main.applyFileManagerOptions(
        standardFileManager,
        List.of(
            "--source-path=" + sourceDir,
            "--class-path=" + classDir,
            "-encoding",
            "utf8",
            "-Xdoclint:none"));

    var wrapped = Main.ignoreModuleInfoFileManager(standardFileManager);
    assertTrue(wrapped instanceof StandardJavaFileManager);

    var sourceLocations = new ArrayList<File>();
    wrapped.getLocation(StandardLocation.SOURCE_PATH).forEach(sourceLocations::add);
    assertEquals(List.of(sourceDir.toFile()), sourceLocations);

    var classLocations = new ArrayList<File>();
    wrapped.getLocation(StandardLocation.CLASS_PATH).forEach(classLocations::add);
    assertEquals(List.of(classDir.toFile()), classLocations);

    assertNull(
        wrapped.getJavaFileForInput(
            StandardLocation.SOURCE_PATH, "module-info", JavaFileObject.Kind.SOURCE));
    assertNotNull(
        wrapped.getJavaFileForInput(
            StandardLocation.SOURCE_PATH, "com.example.Sample", JavaFileObject.Kind.SOURCE));
  }

  @Test
  public void testDocletAndAsmCollectMethodThrownTypes() throws Exception {
    Path sourceDir = tempFolder.newFolder("throws-src").toPath();
    Path classesDir = tempFolder.newFolder("throws-classes").toPath();
    Path pkgDir = sourceDir.resolve("com/example");
    Files.createDirectories(pkgDir);
    Path sourceFile = pkgDir.resolve("Thrower.java");
    Files.writeString(
        sourceFile,
        "package com.example;\n"
            + "import java.io.IOException;\n"
            + "public class Thrower {\n"
            + "  public void fail() throws IOException, IllegalArgumentException {}\n"
            + "  public <E extends Exception> void failGeneric() throws E {}\n"
            + "}\n");

    var compiler = ToolProvider.getSystemJavaCompiler();
    assertNotNull(compiler);
    assertEquals(0, compiler.run(null, null, null, "-d", classesDir.toString(), sourceFile.toString()));

    var javaDoc = ToolProvider.getSystemDocumentationTool();
    var fileManager = javaDoc.getStandardFileManager(null, null, null);
    var fileObjects =
        List.of(fileManager.getJavaFileObjects(sourceFile.toFile()).iterator().next());
    var options = new SummarizerOptions();
    options.sourcePath = sourceDir.toString();
    options.classPath = classesDir.toString();
    options.useModules = false;

    SummarizerDoclet.classes = null;
    var docletClasses = Main.runDoclet(javaDoc, fileObjects, options);
    var asmClasses =
        com.github.dart_lang.jnigen.apisummarizer.disasm.AsmSummarizer.run(
            List.of(Files.newInputStream(classesDir.resolve("com/example/Thrower.class"))));

    for (var classes : List.of(docletClasses, asmClasses)) {
      var thrower = classes.get("com.example.Thrower");
      assertNotNull(thrower);
      var methodsByName = new LinkedHashMap<String, com.github.dart_lang.jnigen.apisummarizer.elements.Method>();
      for (var method : thrower.methods) {
        methodsByName.put(method.name, method);
      }
      var failMethod = methodsByName.get("fail");
      assertNotNull(failMethod);
      assertEquals(2, failMethod.thrownTypes.size());
      assertEquals("java.io.IOException", failMethod.thrownTypes.get(0).shorthand);
      assertEquals("java.lang.IllegalArgumentException", failMethod.thrownTypes.get(1).shorthand);

      var failGenericMethod = methodsByName.get("failGeneric");
      assertNotNull(failGenericMethod);
      assertEquals(1, failGenericMethod.thrownTypes.size());
      assertEquals("E", failGenericMethod.thrownTypes.get(0).shorthand);
    }
  }
}
