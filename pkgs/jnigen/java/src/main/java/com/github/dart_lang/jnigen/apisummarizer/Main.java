// Copyright (c) 2022, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

package com.github.dart_lang.jnigen.apisummarizer;

import com.github.dart_lang.jnigen.apisummarizer.disasm.AsmSummarizer;
import com.github.dart_lang.jnigen.apisummarizer.doclet.SummarizerDoclet;
import com.github.dart_lang.jnigen.apisummarizer.elements.ClassDecl;
import com.github.dart_lang.jnigen.apisummarizer.util.ClassFinder;
import com.github.dart_lang.jnigen.apisummarizer.util.CoreClassFinder;
import com.github.dart_lang.jnigen.apisummarizer.util.JsonWriter;
import com.github.dart_lang.jnigen.apisummarizer.util.StreamUtil;
import java.io.*;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.util.*;
import javax.tools.DocumentationTool;
import javax.tools.JavaFileObject;
import javax.tools.StandardJavaFileManager;
import javax.tools.StandardLocation;
import javax.tools.ToolProvider;
import jdk.javadoc.doclet.Doclet;

public class Main {
  public enum Backend {
    /** Produce API descriptions from source files using Doclet API. */
    DOCLET,
    /** Produce API descriptions from class files under classpath. */
    ASM,
    /** Prefer source but fall back to JARs in classpath if sources not found. */
    AUTO,
  }

  static SummarizerOptions options;

  /**
   * Wraps a {@link StandardJavaFileManager} to hide {@code module-info.java} files on the source
   * path when running in unnamed-module mode ({@code !options.useModules}). Without this, a {@code
   * module-info.java} inside any dependency's {@code -sources.jar} causes javadoc to switch into
   * modular mode and fail when module dependencies are only on the classpath.
   *
   * <p>Uses a {@link Proxy} implementing {@link StandardJavaFileManager} so that {@code instanceof
   * StandardJavaFileManager} remains true and all methods across JDK versions delegate cleanly.
   */
  static StandardJavaFileManager ignoreModuleInfoFileManager(StandardJavaFileManager delegate) {
    return (StandardJavaFileManager)
        Proxy.newProxyInstance(
            StandardJavaFileManager.class.getClassLoader(),
            new Class<?>[] {StandardJavaFileManager.class},
            (proxy, method, args) -> {
              if (method.getName().equals("getJavaFileForInput")
                  && args != null
                  && args.length == 3
                  && args[0] == StandardLocation.SOURCE_PATH
                  && args[2] == JavaFileObject.Kind.SOURCE
                  && "module-info".equals(args[1])) {
                return null;
              }
              try {
                return method.invoke(delegate, args);
              } catch (InvocationTargetException e) {
                throw e.getCause();
              }
            });
  }

  /**
   * Applies file-manager CLI options directly to {@code fileManager}.
   *
   * <p>On JDK 17 (prior to JDK-8276892), {@code jdk.javadoc.internal.tool.Start} only forwards
   * file-manager options such as {@code --source-path}, {@code --class-path}, and {@code -encoding}
   * when the file manager is an instance of the internal {@code BaseFileManager} class.
   * Pre-applying them ensures wrapped file managers receive those options on JDK 17 as well as
   * newer JDKs.
   */
  static void applyFileManagerOptions(StandardJavaFileManager fileManager, List<String> cli) {
    var it = cli.iterator();
    while (it.hasNext()) {
      var arg = it.next();
      int eq = arg.startsWith("--") ? arg.indexOf('=') : -1;
      if (eq != -1) {
        var name = arg.substring(0, eq);
        var value = arg.substring(eq + 1);
        if (fileManager.isSupportedOption(name) == 1) {
          fileManager.handleOption(name, List.of(value).iterator());
        }
      } else {
        fileManager.handleOption(arg, it);
      }
    }
  }

  public static Map<String, ClassDecl> runDocletWithClass(
      DocumentationTool javaDoc,
      Class<? extends Doclet> docletClass,
      List<JavaFileObject> fileObjects,
      SummarizerOptions options) {
    var cli = new ArrayList<String>();
    if (options.sourcePath != null) {
      cli.add((options.useModules ? "--module-" : "--") + "source-path=" + options.sourcePath);
    }
    if (options.classPath != null) {
      cli.add("--class-path=" + options.classPath);
    }
    cli.addAll(List.of("-encoding", "utf8"));

    if (options.toolArgs != null) {
      cli.addAll(List.of(options.toolArgs.split(" ")));
    }

    var standardFileManager = javaDoc.getStandardFileManager(null, null, null);
    StandardJavaFileManager fileManager;
    if (options.useModules) {
      fileManager = standardFileManager;
    } else {
      applyFileManagerOptions(standardFileManager, cli);
      fileManager = ignoreModuleInfoFileManager(standardFileManager);
    }

    javaDoc.getTask(null, fileManager, System.err::println, docletClass, cli, fileObjects).call();

    return SummarizerDoclet.getClasses();
  }

  public static Map<String, ClassDecl> runDoclet(
      DocumentationTool javaDoc, List<JavaFileObject> javaFileObjects, SummarizerOptions options) {
    return runDocletWithClass(javaDoc, SummarizerDoclet.class, javaFileObjects, options);
  }

  public static void main(String[] args) throws FileNotFoundException {
    options = SummarizerOptions.parseArgs(args);
    OutputStream output;

    if (options.outputFile == null || options.outputFile.equals("-")) {
      output = System.out;
    } else {
      output = new FileOutputStream(options.outputFile);
    }
    List<String> sourcePaths =
        options.sourcePath != null
            ? Arrays.asList(options.sourcePath.split(File.pathSeparator))
            : List.of();
    List<String> classPaths =
        options.classPath != null
            ? Arrays.asList(options.classPath.split(File.pathSeparator))
            : List.of();

    var javaDoc = ToolProvider.getSystemDocumentationTool();

    var sourceClasses = new LinkedHashMap<String, List<JavaFileObject>>();
    var binaryClasses = new LinkedHashMap<String, List<InputStream>>();

    for (var qualifiedName : options.args) {
      sourceClasses.put(qualifiedName, null);
      binaryClasses.put(qualifiedName, null);
    }

    if (options.backend != Backend.ASM) {
      ClassFinder.findJavaSources(
          sourceClasses, sourcePaths, javaDoc.getStandardFileManager(null, null, null));
    }

    if (options.backend != Backend.DOCLET) {
      ClassFinder.findJavaClasses(binaryClasses, classPaths);
    }

    var notFound = new ArrayList<String>();
    for (var qualifiedName : options.args) {
      var foundSource = sourceClasses.get(qualifiedName) != null;
      var foundBinary = binaryClasses.get(qualifiedName) != null;
      if (!foundBinary && !foundSource) {
        Map<String, InputStream> inputStreams = null;
        try {
          inputStreams = CoreClassFinder.findAll(qualifiedName);
        } catch (IOException e) {
          throw new RuntimeException(e);
        }
        if (inputStreams != null) {
          inputStreams.forEach(
              (className, inputStream) -> {
                var list = new ArrayList<InputStream>();
                list.add(inputStream);
                binaryClasses.put(className, list);
              });
        } else {
          notFound.add(qualifiedName);
        }
      }
    }

    if (!notFound.isEmpty()) {
      System.err.println("Not found: " + notFound);
      System.exit(1);
    }

    var classStreamProviders = StreamUtil.flattenListValues(binaryClasses);
    var sourceFiles = StreamUtil.flattenListValues(sourceClasses);

    switch (options.backend) {
      case DOCLET:
        JsonWriter.writeJSON(runDoclet(javaDoc, sourceFiles, options).values(), output);
        break;
      case ASM:
        JsonWriter.writeJSON(AsmSummarizer.run(classStreamProviders).values(), output);
        break;
      case AUTO:
        Map<String, ClassDecl> classes = new LinkedHashMap<>();
        // Prefer DOCLET as the source of summary if a class exists in both ASM and DOCLET.
        if (!classStreamProviders.isEmpty()) {
          classes.putAll(AsmSummarizer.run(classStreamProviders));
        }
        if (!sourceFiles.isEmpty()) {
          classes.putAll(runDoclet(javaDoc, sourceFiles, options));
        }
        JsonWriter.writeJSON(classes.values(), output);
        break;
    }
  }
}
